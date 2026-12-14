// PET (D100; Corrections 3.44): a TEST config for the Hardhat node behind
// mock_sepolia.py only: the chain image's node, run with Sepolia's chain ID
// (11155111), so it takes transactions signed for Sepolia. Never used to
// deploy or compile.
module.exports = {
  networks: {
    hardhat: {
      chainId: 11155111
    }
  }
};
