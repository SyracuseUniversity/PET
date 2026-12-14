// PET (B2; D70, 4a): a smoke test, so that `npx hardhat test` exercises the
// contract instead of passing with no tests. It runs on Hardhat's own
// in-process chain.
const { expect } = require("chai");
const { anyValue } =
  require("@nomicfoundation/hardhat-chai-matchers/withArgs");
const { ethers } = require("hardhat");

describe("PET_Contract", function () {
  async function deploy() {
    const [creator, verifier] = await ethers.getSigners();
    const petContract = await ethers.deployContract("PET_Contract");
    await petContract.waitForDeployment();
    const hash = ethers.keccak256(ethers.toUtf8Bytes("PET smoke test"));
    return { petContract, creator, verifier, hash };
  }

  it("creates a record and reads it back", async function () {
    const { petContract, creator, hash } = await deploy();
    await expect(petContract.createRecord(hash))
      .to.emit(petContract, "RecordCreated")
      .withArgs(1, hash, creator.address, anyValue);
    expect(await petContract.recordCount()).to.equal(1);
    const record = await petContract.getRecord(1);
    expect(record.fileHash).to.equal(hash);
    expect(record.creator).to.equal(creator.address);
    expect(record.isActive).to.equal(true);
  });

  it("records a verification by a valid role", async function () {
    const { petContract, verifier, hash } = await deploy();
    await petContract.createRecord(hash);
    await expect(petContract.connect(verifier).verifyRecord(1, "logger", "ok"))
      .to.emit(petContract, "RecordVerified")
      .withArgs(1, verifier.address, "logger", "ok", anyValue);
    expect(await petContract.getVerificationCount(1)).to.equal(1);
    const v = await petContract.getVerification(1, 0);
    expect(v.verifier).to.equal(verifier.address);
    expect(v.role).to.equal("logger");
  });

  it("rejects a bad role and a missing or inactive record", async function () {
    const { petContract, hash } = await deploy();
    await petContract.createRecord(hash);
    await expect(petContract.verifyRecord(1, "forester", "x"))
      .to.be.revertedWith("Invalid role");
    await expect(petContract.getRecord(2))
      .to.be.revertedWith("Record does not exist");
    await petContract.deactivateRecord(1);
    await expect(petContract.verifyRecord(1, "logger", "x"))
      .to.be.revertedWith("Record is not active");
  });
});
