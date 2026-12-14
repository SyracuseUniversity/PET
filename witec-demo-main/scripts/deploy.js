const hre = require("hardhat");

async function main() {
  console.log("Deploying PET_Contract...");

  const PETContract = await hre.ethers.getContractFactory("PET_Contract");
  const petContract = await PETContract.deploy();

  await petContract.waitForDeployment();

  const address = await petContract.getAddress();
  console.log("PET_Contract deployed to:", address);
  // PET (D94): the block that deployed it names this run of the chain. A
  // chain started again and deployed again has another block hash there,
  // which the gateway reports and the phone compares (3.38, B).
  const receipt = await petContract.deploymentTransaction().wait();

  // Save deployment info. PET (B2): in the chain container it goes to the
  // state volume, which the gateway reads (B1).
  const fs = require('fs');
  const out = process.env.PET_DEPLOYMENT_FILE || 'deployment.json';
  const deploymentInfo = {
    address: address,
    network: hre.network.name,
    chainId: Number((await hre.ethers.provider.getNetwork()).chainId),
    deployBlock: receipt.blockNumber,
    deployBlockHash: receipt.blockHash,
    timestamp: new Date().toISOString()
  };

  fs.writeFileSync(out, JSON.stringify(deploymentInfo, null, 2));
  console.log("Deployment info saved to", out);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});