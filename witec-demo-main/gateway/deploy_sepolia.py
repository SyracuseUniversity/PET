"""PET (D100; Corrections 3.41, 5; 3.44): deploy PET_Contract to Sepolia,
once. Run by ledger.sh <host> deploy-sepolia, in the gateway image, with
the host's Sepolia settings and key (never Hardhat's), against the one
access point the settings name. Usage:
  deploy_sepolia.py <PET_Contract.json> [--finish <deploy transaction>]

It checks the chain (11155111), the key's account and the balance; asks the
node for the gas and the fees (capped at the ceiling) and shows the cost;
sends the artifact's creation code; waits for the receipt, then until the
block is final (about 15 minutes); reads the block's hash again from the
final chain; checks the code at the new address against the artifact; and
prints the deployment record, one line of JSON after "PET-DEPLOYMENT: ",
which ledger.sh writes to the record file. Progress goes to stderr.

D106: --finish sends nothing. For a deploy already sent from this host's
account whose record was not written (the wait was cut short), it waits
for that transaction's receipt and finality and makes the same checks and
record, so PET_Contract is still deployed once; it may be run again. The
finality wait asks again when the access point drops a connection.
"""
import datetime
import json
import os
import sys
import time

import requests
import sepolia
from web3 import Web3
from web3.exceptions import TimeExhausted

# D106: the network's own per-transaction maximum (EIP-7825, 2**24). Since
# Glamsterdam's state-creation costs (EIP-8037; Sepolia, 6 Oct) the node
# estimates PET_Contract's deploy at 13,218,605 gas, 16,523,256 with the
# margin (measured 10 Nov); 8,000,000 refused it. The balance check below
# still refuses a deploy the account cannot pay at the capped fee.
DEPLOY_GAS_MAX = 16_777_216
RECEIPT_WAIT_S = 600
FINALITY_POLL_S = 15
FINALITY_WAIT_S = 3600


def say(msg):
    print("deploy_sepolia: " + msg, file=sys.stderr, flush=True)


def main(artifact_path, finish=None):
    s = sepolia.Settings()
    w3 = s.provider()
    acct = sepolia.key_account(os.environ.get("PRIVATE_KEY", ""))
    sepolia.check_account(acct.address, s)
    with open(artifact_path, encoding="utf-8") as f:
        art = json.load(f)
    if art.get("contractName") != "PET_Contract" or not art.get("bytecode", "").startswith("0x60"):
        sys.exit("PET: %s is not PET_Contract's artifact" % artifact_path)
    want = sepolia.code_hash(art["deployedBytecode"])
    try:
        chain_id = w3.eth.chain_id
    except Exception as e:
        sys.exit("PET: the access point %s did not answer (%s)" % (s.host, s.redact(e)))
    if chain_id != sepolia.CHAIN_ID:
        sys.exit("PET: %s answers chain ID %s, not Sepolia's %d" % (s.host, chain_id, sepolia.CHAIN_ID))
    balance = w3.eth.get_balance(acct.address)
    say("account %s on chain %d via %s: %.6f ETH" % (acct.address, chain_id, s.host, balance / 1e18))
    if finish is not None:
        # D106: nothing is sent; the deploy already sent is finished.
        h = finish[2:] if finish.startswith("0x") else finish
        if len(h) != 64 or any(c not in "0123456789abcdefABCDEF" for c in h):
            sys.exit("PET: --finish needs the deploy's transaction hash (0x and 64 hex digits)")
        tx_hash = bytes.fromhex(h)
        sent = w3.eth.get_transaction(tx_hash)
        if sent["from"].lower() != acct.address.lower() or sent["to"] is not None:
            sys.exit("PET: %s is not a deploy from this host's account %s" % (finish, acct.address))
        say("finishing the deploy sent as %s; nothing is sent" % Web3.to_hex(tx_hash))
    else:
        if balance < s.min_balance_wei:
            sys.exit("PET: the balance is below the minimum %s ETH" % (s.min_balance_wei / 1e18))
        try:
            max_fee, tip = sepolia.fees(w3, s)
            gas = sepolia.gas_for(w3.eth.estimate_gas({"from": acct.address, "data": art["bytecode"]}),
                                  DEPLOY_GAS_MAX)
        except sepolia.Refused as e:
            sys.exit("PET: not deployed: %s" % e)
        say("gas %d at most %.3f gwei: at most %.6f ETH" % (gas, max_fee / 1e9, gas * max_fee / 1e18))
        if balance < gas * max_fee:
            sys.exit("PET: the balance cannot pay for the deploy")
        nonce = w3.eth.get_transaction_count(acct.address, "pending")
        tx = {"from": acct.address, "data": art["bytecode"], "gas": gas, "maxFeePerGas": max_fee,
              "maxPriorityFeePerGas": tip, "nonce": nonce, "chainId": sepolia.CHAIN_ID, "value": 0}
        signed = acct.sign_transaction(tx)
        tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
        say("sent %s; waiting for its receipt" % Web3.to_hex(tx_hash))
    try:
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=RECEIPT_WAIT_S, poll_latency=2)
    except TimeExhausted:
        sys.exit("PET: no receipt for %s within %d s: look it up on Sepolia Etherscan; do not deploy "
                 "again before it is settled" % (Web3.to_hex(tx_hash), RECEIPT_WAIT_S))
    if receipt.status != 1 or not receipt.contractAddress:
        sys.exit("PET: the deploy %s failed (status %s)" % (Web3.to_hex(tx_hash), receipt.status))
    say("PET_Contract at %s, block %d; waiting until that block is final" % (receipt.contractAddress,
                                                                            receipt.blockNumber))
    t0 = time.monotonic()
    final = -1
    while True:
        try:
            final = w3.eth.get_block("finalized")["number"]
        except (requests.exceptions.RequestException, OSError) as e:
            # D106: an access point may drop a connection; ask again.
            say("the access point did not answer (%s); asking again" % s.redact(type(e).__name__))
        if final >= receipt.blockNumber:
            break
        if time.monotonic() - t0 > FINALITY_WAIT_S:
            sys.exit("PET: block %d not final after %d s (finalized: %d): the contract is at %s; finish "
                     "later with ledger.sh <host> deploy-sepolia --finish %s, never a second deploy"
                     % (receipt.blockNumber, FINALITY_WAIT_S, final, receipt.contractAddress,
                        Web3.to_hex(tx_hash)))
        time.sleep(FINALITY_POLL_S)
    # Read the receipt again from the final chain: a reorganisation before
    # finality could have moved the transaction to another block.
    receipt = w3.eth.get_transaction_receipt(tx_hash)
    block = w3.eth.get_block(receipt.blockNumber)
    if block["hash"] != receipt.blockHash:
        sys.exit("PET: the deploy block's hash changed while it was read: run again")
    code = w3.eth.get_code(receipt.contractAddress)
    if sepolia.code_hash(code) != want:
        sys.exit("PET: the code at %s is not PET_Contract's" % receipt.contractAddress)
    record = {
        "address": receipt.contractAddress,
        "network": "sepolia",
        "chainId": sepolia.CHAIN_ID,
        "deployBlock": receipt.blockNumber,
        "deployBlockHash": Web3.to_hex(block["hash"]).lower(),
        "deployTransaction": Web3.to_hex(tx_hash),
        "deployer": acct.address,
        "codeHash": want,
        "accessPoint": s.host,
        "timestamp": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    say("final; the code is PET_Contract's")
    print("PET-DEPLOYMENT: " + json.dumps(record, sort_keys=True), flush=True)


if __name__ == "__main__":
    if len(sys.argv) == 2:
        main(sys.argv[1])
    elif len(sys.argv) == 4 and sys.argv[2] == "--finish":
        main(sys.argv[1], sys.argv[3])
    else:
        sys.exit(__doc__)
