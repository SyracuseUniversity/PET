// PET (B2; D70, 2 and 4b): the lean set, not the toolbox. No Sepolia
// network and no dotenv until B11: nothing here reaches outside the stack.
// localhost is the stack's own Hardhat node; its chain ID is checked, so a
// deploy to any other chain fails.
require("@nomicfoundation/hardhat-ethers");
require("@nomicfoundation/hardhat-chai-matchers");

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: "0.8.28",
  networks: {
    localhost: {
      url: "http://127.0.0.1:8545",
      chainId: 31337
    }
  }
};
