from flask import Flask, request, jsonify
from web3 import Web3
from web3.exceptions import BlockNotFound, TimeExhausted
import hmac
import json
import logging
import os
import sys
import threading
from dotenv import load_dotenv

# Configuration. PET (B1, in containers; Handoff 2 Section 9): from the
# environment that deploy/ledger/compose.yaml sets, and PET_Contract's
# address from the chain's state volume, where scripts/deploy.js records
# it (Hardhat) or ledger.sh copies the committed Sepolia record. No Infura
# (D70, 4b). D99, D100: the chain is chosen by the host's settings,
# PET_CHAIN, Hardhat by default; with Sepolia the gateway contacts the one
# access point named there and nothing else (D71, 6, revised by D100, f).
CHAIN = os.getenv('PET_CHAIN', 'hardhat')
if CHAIN not in ('hardhat', 'sepolia'):
    sys.exit(f"PET: PET_CHAIN is {CHAIN!r}, not hardhat or sepolia: refusing to start")
SEPOLIA = CHAIN == 'sepolia'
if SEPOLIA:
    import sepolia
    SEPOLIA_SETTINGS = sepolia.Settings()
RPC_URL = os.getenv('PET_RPC_URL', 'http://127.0.0.1:8545')
STATE_DIR = os.getenv('PET_STATE_DIR', '/pet/state')
with open(os.path.join(STATE_DIR, 'deployment.json'), 'r') as f:
    DEPLOYMENT = json.load(f)
CONTRACT_ADDRESS = DEPLOYMENT['address']
# D94: this run of the chain, named by the hash of the block that deployed
# the contract (scripts/deploy.js). A chain started again has another hash
# at that block, or none, so the phone can tell its records are gone.
DEPLOY_BLOCK = DEPLOYMENT.get('deployBlock')
CHAIN_RUN = (DEPLOYMENT.get('deployBlockHash') or '').lower()
CHAIN_RESTARTED = ("The chain has restarted since PET_Contract was deployed, so "
                   "its records are gone: run ledger.sh up (or pet-mac.sh up).")
# D100: a node that does not answer is not a restarted chain; nothing was
# sent, and the records are where they were.
RPC_UNREACHABLE = ("The gateway cannot reach its chain's node just now; nothing was "
                   "sent. Try again shortly.")
# A Hardhat chain starts again from block 0 at every start.
DEPLOYMENT_BLOCK = 0
PRIVATE_KEY = os.getenv('PRIVATE_KEY')
# The guard (D70, 4d): the gateway runs only on the stack's own chain, or
# on Sepolia when the host's settings say so (D100).
CHAIN_ID = sepolia.CHAIN_ID if SEPOLIA else 31337
# The chain's name on the dashboard, from the host's settings file; the
# dashboard shows it with the chain ID the node itself reports.
CHAIN_NAME = os.getenv('PET_CHAIN_NAME', 'unnamed chain')
# Sepolia Etherscan, for the dashboard's links (D100); empty on Hardhat.
EXPLORER_URL = SEPOLIA_SETTINGS.explorer if SEPOLIA else ''
# GW-01 (D72, 4): each phone's own key, as name:key pairs separated by
# commas. A write needs one in the X-PET-Key header; reads stay open.
WRITE_ENDPOINTS = ('create_record', 'verify_record', 'deactivate_record')
PHONE_KEYS = []
for pair in filter(None, os.getenv('PET_GATEWAY_PHONE_KEYS', '').split(',')):
    name, _, key = pair.partition(':')
    # An empty or short key would let a write through without a real one.
    if not name or len(key) < 16:
        sys.exit("PET: a phone key in PET_GATEWAY_PHONE_KEYS is not name:key "
                 "with a key of 16 characters or more: refusing to start")
    PHONE_KEYS.append((name, key.encode()))

def get_gas_prices():
    """Fees for the local Hardhat chain. PET (B1): the Infura gas lookup is
    removed (it cost up to 5 s a write, and reached outside the private
    network); these were its fallback values."""
    return {
        'max_fee_per_gas_gwei': 15.0,
        'max_priority_fee_per_gas_gwei': 2.0,
        'gas_limit_create': 300000,
        'gas_limit_verify': 300000,
        'gas_limit_deactivate': 300000
    }
    

# Load environment variables
load_dotenv()

app = Flask(__name__)
# PET (B1): gunicorn serves the gateway itself, with no proxy in front, so
# X-Forwarded-* headers are not trusted (ProxyFix removed). Info lines (each
# write, and the phone it came from) go to the container's log.
app.logger.setLevel(logging.INFO)


@app.before_request
def require_phone_key():
    """GW-01 (D72, 4): a write needs a phone's own key in X-PET-Key,
    compared in constant time. Without one: 401, and nothing reaches the
    chain."""
    if request.endpoint not in WRITE_ENDPOINTS:
        return None
    given = request.headers.get('X-PET-Key', '').encode()
    for name, key in PHONE_KEYS:
        if hmac.compare_digest(given, key):
            app.logger.info(f"{request.path} from {name}")
            return None
    return jsonify({"success": False, "error": "unauthorized"}), 401


@app.before_request
def refuse_writes_to_another_run():
    """D94 (3.38, A+): a write, once its key is good, goes only to the run
    of the chain the contract was deployed on. After a restart the chain
    is empty: a write would use its first nonce, and the contract, when
    deployed again, would land at another address (3.33). Refused with a
    503, and nothing is sent to the chain. D100: a node that does not
    answer is refused with a 409 (the phone's "not sent"), not taken for a
    restart."""
    if request.endpoint not in WRITE_ENDPOINTS:
        return None
    try:
        if same_run():
            return None
    except Unreachable as e:
        app.logger.warning(f"{request.path} refused: the node did not answer ({e})")
        return jsonify({"success": False, "error": "rpc_unreachable",
                        "message": RPC_UNREACHABLE}), 409
    app.logger.warning(f"{request.path} refused: the chain has restarted")
    return jsonify({"success": False, "error": "chain_restarted",
                    "message": CHAIN_RESTARTED}), 503


def err(e):
    """An error's text for an answer or the log: on Sepolia the access
    point's key is never in it (D100; Corrections 3.41, 2)."""
    return SEPOLIA_SETTINGS.redact(e) if SEPOLIA else str(e)


class Unreachable(Exception):
    """D100: the chain's node did not answer (connection, timeout, an HTTP
    error from the access point)."""


# Initialize Web3. On Sepolia: the one access point the settings name.
if SEPOLIA:
    w3 = SEPOLIA_SETTINGS.provider()
    account = sepolia.key_account(PRIVATE_KEY or '')
else:
    w3 = Web3(Web3.HTTPProvider(RPC_URL))
    account = w3.eth.account.from_key(PRIVATE_KEY)
# D100: Sepolia's writes, one at a time, with the gateway's own nonce count.
WRITE_LOCK = threading.Lock()
NONCES = sepolia.Nonces() if SEPOLIA else None

# Load contract ABI: the chain image's own artifact, which ledger.sh up
# copies into the state volume beside the address.
with open(os.path.join(STATE_DIR, 'PET_Contract.json'), 'r') as f:
    contract_data = json.load(f)
    contract_abi = contract_data['abi']

# Initialize contract
contract = w3.eth.contract(address=CONTRACT_ADDRESS, abi=contract_abi)


def chain_run_now():
    """The hash of the chain's block at DEPLOY_BLOCK now, '0x' and lower
    case; None if the chain has no such block (D94). D100: Unreachable if
    the node does not answer, which is not another run."""
    try:
        return Web3.to_hex(w3.eth.get_block(DEPLOY_BLOCK)['hash']).lower()
    except BlockNotFound:
        return None
    except Exception as e:
        raise Unreachable(err(e)) from e


def same_run():
    """Whether the chain is still the run the contract was deployed on;
    raises Unreachable if its node does not answer (D100)."""
    return bool(CHAIN_RUN) and chain_run_now() == CHAIN_RUN


def guard_sepolia():
    """D100 (Corrections 3.41, 2): refuse to start unless the access point
    named in the settings answers as Sepolia (11155111) and the deployment
    record says so; the code at the recorded address is PET_Contract's (the
    artifact's runtime code, and the record's hash of it); the deploy
    block is the recorded one and final; the key's account is the one the
    settings name and none of Hardhat's; its balance is at least the
    minimum; and there is a phone key."""
    s = SEPOLIA_SETTINGS
    try:
        chain_id = w3.eth.chain_id
    except Exception as e:
        sepolia.die(f"the access point {s.host} did not answer ({err(e)})")
    if chain_id != sepolia.CHAIN_ID:
        sepolia.die(f"{s.host} answers chain ID {chain_id}, not Sepolia's {sepolia.CHAIN_ID}")
    if DEPLOYMENT.get('chainId') != sepolia.CHAIN_ID:
        sepolia.die(f"the deployment record is for chain {DEPLOYMENT.get('chainId')}, not Sepolia")
    want = sepolia.code_hash(contract_data['deployedBytecode'])
    code = w3.eth.get_code(CONTRACT_ADDRESS)
    if not code or sepolia.code_hash(code) != want or str(DEPLOYMENT.get('codeHash', '')).lower() != want:
        sepolia.die(f"the code at {CONTRACT_ADDRESS} is not PET_Contract's (the artifact's {want[:14]}...)")
    if DEPLOY_BLOCK is None or not CHAIN_RUN:
        sepolia.die("the deployment record names no deploy block")
    try:
        if not same_run():
            sepolia.die(f"block {DEPLOY_BLOCK} is not the one that deployed the contract")
    except Unreachable as e:
        sepolia.die(f"the access point {s.host} did not answer ({e})")
    final = w3.eth.get_block('finalized')['number']
    if DEPLOY_BLOCK > final:
        sepolia.die(f"the deploy block {DEPLOY_BLOCK} is not final yet (finalized: {final})")
    sepolia.check_account(account.address, s)
    balance = w3.eth.get_balance(account.address)
    if balance < s.min_balance_wei:
        sepolia.die(f"the account's balance, {balance / 1e18:.6f} ETH, is below the minimum "
                    f"{s.min_balance_wei / 1e18} ETH")
    if not PHONE_KEYS:
        sepolia.die("no phone keys in PET_GATEWAY_PHONE_KEYS")


def guard():
    """The guard (D70, 4d): refuse to start unless the chain is the stack's
    own (chain ID 31337), PET_Contract's code is at the recorded address on
    the run of the chain it was deployed on (D94), and the key is the
    chain's own first account (Hardhat's #0, the funded one that deployed
    it), and unless there is a phone key (GW-01). On Sepolia (D100):
    guard_sepolia."""
    if SEPOLIA:
        return guard_sepolia()
    chain_id = w3.eth.chain_id
    if chain_id != CHAIN_ID:
        sys.exit(f"PET: chain ID {chain_id}, not {CHAIN_ID}: refusing to start")
    if not w3.eth.get_code(CONTRACT_ADDRESS):
        sys.exit(f"PET: no contract code at {CONTRACT_ADDRESS}: refusing to start")
    if DEPLOY_BLOCK is None or not CHAIN_RUN:
        sys.exit("PET: deployment.json names no deploy block (it predates D94): "
                 "run ledger.sh down, then up: refusing to start")
    if not same_run():
        sys.exit(f"PET: block {DEPLOY_BLOCK} is not the one that deployed the "
                 f"contract: refusing to start")
    first = w3.eth.accounts[0] if w3.eth.accounts else None
    if account.address != first:
        sys.exit(f"PET: the key's account {account.address} is not the chain's "
                 f"first account {first}: refusing to start")
    if not PHONE_KEYS:
        sys.exit("PET: no phone keys in PET_GATEWAY_PHONE_KEYS: refusing to start")


guard()

@app.route('/health', methods=['GET'])
def health_check():
    try:
        # D100: a node that does not answer is "unreachable", a 503 the
        # phone shows as not reachable, never "chain_restarted".
        try:
            run_ok = same_run()
        except Unreachable:
            return jsonify({"status": "rpc_unreachable", "connected": False,
                            "chain_name": CHAIN_NAME,
                            "contract_address": CONTRACT_ADDRESS,
                            "message": RPC_UNREACHABLE}), 503
        # D94: on another run of the chain, the contract and its records
        # are gone: say so, with a 503, rather than fail on recordCount.
        if not run_ok:
            return jsonify({"status": "chain_restarted", "connected": False,
                            "chain_id": w3.eth.chain_id, "chain_name": CHAIN_NAME,
                            "contract_address": CONTRACT_ADDRESS,
                            "message": CHAIN_RESTARTED}), 503
        block = w3.eth.block_number
        record_count = contract.functions.recordCount().call()
        
        # Get ETH balance
        balance_wei = w3.eth.get_balance(account.address)
        balance_eth = w3.from_wei(balance_wei, 'ether')
        
        body = {
            "status": "healthy",
            "connected": True,
            "latest_block": block,
            "chain_id": w3.eth.chain_id,
            "chain_name": CHAIN_NAME,
            "account": account.address,
            "contract_address": CONTRACT_ADDRESS,
            # D94: this run of the chain, which the phone keeps with each
            # record it sends.
            "chain_run": CHAIN_RUN,
            "deploy_block": DEPLOY_BLOCK,
            "total_records": record_count,
            "eth_balance": float(balance_eth),
            "eth_balance_formatted": f"{balance_eth:.6f} ETH"
        }
        # D100: Sepolia Etherscan, for the dashboard's links (not on Hardhat).
        if EXPLORER_URL:
            body["explorer_url"] = EXPLORER_URL
        return jsonify(body)
    except Exception as e:
        return jsonify({"status": "error", "message": err(e)}), 500

@app.route('/check-pending', methods=['GET'])
def check_pending():
    try:
        pending_count = w3.eth.get_transaction_count(account.address, 'pending')
        latest_count = w3.eth.get_transaction_count(account.address, 'latest')
        
        return jsonify({
            "latest_nonce": latest_count,
            "pending_nonce": pending_count,
            "stuck_transactions": pending_count - latest_count,
            "account": account.address
        })
    except Exception as e:
        return jsonify({"error": err(e)})

@app.route('/create-record', methods=['POST'])
def create_record():
    try:
        data = request.json
        file_hash = data['fileHash']
        
        # Convert string hash to bytes32 if needed
        if isinstance(file_hash, str):
            if file_hash.startswith('0x'):
                file_hash = bytes.fromhex(file_hash[2:])
            else:
                file_hash = file_hash.encode('utf-8')[:32].ljust(32, b'\x00')

        # D100: on Sepolia, fees and gas from the node and a 20 s wait.
        if SEPOLIA:
            return sepolia_write(contract.functions.createRecord(file_hash), created_answer)

        # Build transaction
        gas_config = get_gas_prices()
        nonce = w3.eth.get_transaction_count(account.address, 'pending')
        transaction = contract.functions.createRecord(file_hash).build_transaction({
            'from': account.address,
            'gas': gas_config['gas_limit_create'],
            'maxFeePerGas': w3.to_wei(gas_config['max_fee_per_gas_gwei'], 'gwei'),
            'maxPriorityFeePerGas': w3.to_wei(gas_config['max_priority_fee_per_gas_gwei'], 'gwei'),
            'nonce': nonce
            # 'gasPrice': w3.to_wei(GWEI, 'gwei'),
            # 'gas': GAS,
            # 'nonce': w3.eth.get_transaction_count(account.address)
        })
        
        # Sign and send transaction
        signed_txn = w3.eth.account.sign_transaction(transaction, PRIVATE_KEY)
        tx_hash = w3.eth.send_raw_transaction(signed_txn.raw_transaction)
        
        # Wait for transaction to be mined and get the record ID
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
        
        # Get the current record count (which is the ID of the record we just created)
        # record_id = contract.functions.recordCount().call()
        try:
            rich_logs = contract.events.RecordCreated().process_receipt(receipt)
            if rich_logs:
                record_id = rich_logs[0]['args']['recordId']
                app.logger.info(f"Record created with ID: {record_id} from event")
            else:
                # Fallback to reading contract state (less reliable)
                record_id = contract.functions.recordCount().call()
                app.logger.warning(f"Used fallback method, record ID: {record_id}")
        except Exception as event_error:
            # Fallback in case event parsing fails
            app.logger.error(f"Event parsing failed: {event_error}")
            record_id = contract.functions.recordCount().call()
        
        return jsonify({
            "success": True,
            "transaction_hash": tx_hash.hex(),
            "record_id": record_id,
            "gas_used": receipt.gasUsed,
            # D94: the run of the chain the record is on.
            "chain_run": CHAIN_RUN,
            "message": "Record created successfully"
        })

    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500


def record_id_from(receipt):
    """The new record's number, from its RecordCreated event."""
    logs = contract.events.RecordCreated().process_receipt(receipt)
    return logs[0]['args']['recordId'] if logs else contract.functions.recordCount().call()


def created_answer(receipt, tx_hash):
    return jsonify({"success": True, "transaction_hash": tx_hash.hex(),
                    "record_id": record_id_from(receipt), "gas_used": receipt.gasUsed,
                    "chain_run": CHAIN_RUN, "message": "Record created successfully"})


def sepolia_write(fn, answer):
    """D100 (Corrections 3.41, 6): one write on Sepolia. Refused with a 409
    before anything is signed (the fee above the ceiling, gas above the
    limit, the balance short, the access point not answering): the phone's
    "not sent". Once sent: the receipt waited for at most 20 s; none by
    then is a 500 "pending" with the transaction, the phone's "outcome
    unknown", which its check settles later."""
    s = SEPOLIA_SETTINGS
    with WRITE_LOCK:
        try:
            max_fee, tip = sepolia.fees(w3, s)
            gas = sepolia.gas_for(fn.estimate_gas({'from': account.address}))
            balance = w3.eth.get_balance(account.address)
            if balance < gas * max_fee:
                raise sepolia.Refused(f"the balance, {balance / 1e18:.6f} ETH, cannot pay for this write")
            nonce = NONCES.take(w3, account.address)
            tx = fn.build_transaction({'from': account.address, 'gas': gas, 'maxFeePerGas': max_fee,
                                       'maxPriorityFeePerGas': tip, 'nonce': nonce,
                                       'chainId': sepolia.CHAIN_ID})
            signed = account.sign_transaction(tx)
        except sepolia.Refused as e:
            app.logger.warning(f"{request.path} refused: {e}")
            return jsonify({"success": False, "error": "refused", "message": str(e)}), 409
        except Exception as e:
            app.logger.warning(f"{request.path} not sent: {err(e)}")
            return jsonify({"success": False, "error": "rpc_unreachable",
                            "message": RPC_UNREACHABLE + " (" + err(e) + ")"}), 409
        try:
            tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
        except Exception as e:
            NONCES.reset()
            return jsonify({"success": False, "error": err(e)}), 500
        NONCES.sent(nonce)
        try:
            receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=sepolia.RECEIPT_WAIT_S,
                                                          poll_latency=sepolia.RECEIPT_POLL_S)
        except TimeExhausted:
            app.logger.warning(f"{request.path}: no receipt within {sepolia.RECEIPT_WAIT_S} s for "
                               f"{Web3.to_hex(tx_hash)}")
            return jsonify({"success": False, "error": "pending", "transaction_hash": Web3.to_hex(tx_hash),
                            "message": f"Sent, but no receipt within {sepolia.RECEIPT_WAIT_S} s: it may "
                                       "be on the chain. Check before sending again."}), 500
        except Exception as e:
            return jsonify({"success": False, "error": err(e), "transaction_hash": Web3.to_hex(tx_hash)}), 500
        if receipt.status != 1:
            return jsonify({"success": False, "error": "reverted", "transaction_hash": Web3.to_hex(tx_hash)}), 500
        app.logger.info(f"{request.path}: {Web3.to_hex(tx_hash)} in block {receipt.blockNumber}")
        return answer(receipt, tx_hash)


@app.route('/verify-record', methods=['POST'])
def verify_record():
    try:
        data = request.json
        record_id = int(data['recordId'])
        role = data.get('role', 'inspector')  # Default role
        remarks = data.get('remarks', '')    # Default empty remarks

        if SEPOLIA:  # D100
            return sepolia_write(contract.functions.verifyRecord(record_id, role, remarks),
                                 lambda r, h: jsonify({"success": True, "transaction_hash": h.hex(),
                                                       "gas_used": r.gasUsed,
                                                       "message": f"Record verified by {role}"}))

        # Build transaction
        gas_config = get_gas_prices()
        nonce = w3.eth.get_transaction_count(account.address, 'pending')
        transaction = contract.functions.verifyRecord(record_id, role, remarks).build_transaction({
            'from': account.address,
            'gas': gas_config['gas_limit_verify'],
            'maxFeePerGas': w3.to_wei(gas_config['max_fee_per_gas_gwei'], 'gwei'),
            'maxPriorityFeePerGas': w3.to_wei(gas_config['max_priority_fee_per_gas_gwei'], 'gwei'),
            'nonce': nonce
            # 'gasPrice': w3.to_wei(GWEI, 'gwei'),
            # 'gas': GAS,
            # 'nonce': w3.eth.get_transaction_count(account.address)
        })
        
        # Sign and send transaction
        signed_txn = w3.eth.account.sign_transaction(transaction, PRIVATE_KEY)
        tx_hash = w3.eth.send_raw_transaction(signed_txn.raw_transaction)
        
        # Wait for confirmation
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
        
        return jsonify({
            "success": True,
            "transaction_hash": tx_hash.hex(),
            "gas_used": receipt.gasUsed,
            "message": f"Record verified by {role}"
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500

@app.route('/get-record', methods=['GET'])
def get_record():
    try:
        record_id = int(request.args.get('recordId'))
        record = contract.functions.getRecord(record_id).call()
        
        return jsonify({
            "success": True,
            "record": {
                "id": record_id,
                "fileHash": record[0].hex(),
                "creator": record[1],
                "createdAt": record[2],
                "isActive": record[3]
            }
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500

@app.route('/get-verifications', methods=['GET'])
def get_verifications():
    try:
        record_id = int(request.args.get('recordId'))
        verifications = contract.functions.getAllVerifications(record_id).call()
        
        verification_list = []
        for i, verification in enumerate(verifications):
            verification_list.append({
                "index": i,
                "verifier": verification[0],
                "role": verification[1],
                "remarks": verification[2],
                "timestamp": verification[3],
                "isActive": verification[4]
            })
        
        return jsonify({
            "success": True,
            "record_id": record_id,
            "verification_count": len(verification_list),
            "verifications": verification_list
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500

@app.route('/get-chain-of-custody', methods=['GET'])
def get_chain_of_custody():
    """Get complete chain of custody for a record"""
    try:
        record_id = int(request.args.get('recordId'))
        
        # Get record details
        record = contract.functions.getRecord(record_id).call()
        
        # Get all verifications
        verifications = contract.functions.getAllVerifications(record_id).call()
        
        # Get transaction hashes from events. D100: not on Sepolia, whose
        # access points refuse a log filter from block 0 (Alchemy's free
        # plan: 10 blocks a request); its dashboard links each account's
        # Etherscan page, which lists every transaction.
        try:
            if SEPOLIA:
                raise LookupError("no event scan on Sepolia")
            # Get creation transaction hash
            creation_filter = contract.events.RecordCreated.create_filter(
                from_block=DEPLOYMENT_BLOCK,
                to_block='latest',
                argument_filters={'recordId': record_id}
            )
            creation_events = creation_filter.get_all_entries()
            creation_tx = f"0x{creation_events[0]['transactionHash'].hex()}" if creation_events else None
            
            # Get verification transaction hashes
            verification_filter = contract.events.RecordVerified.create_filter(
                from_block=DEPLOYMENT_BLOCK,
                to_block='latest', 
                argument_filters={'recordId': record_id}
            )
            verification_events = verification_filter.get_all_entries()
            verification_txs = [f"0x{event['transactionHash'].hex()}" for event in verification_events]
            
        except Exception as e:
            if not SEPOLIA:
                print(f"Error fetching transaction hashes: {e}")
            creation_tx = None
            verification_txs = []
        
        verification_list = []
        for i, verification in enumerate(verifications):
            verification_list.append({
                "step": i + 1,
                "verifier": verification[0],
                "role": verification[1],
                "remarks": verification[2],
                "timestamp": verification[3],
                "date": verification[3],
                "transaction_hash": verification_txs[i] if i < len(verification_txs) else None
            })
        
        return jsonify({
            "success": True,
            "record_id": record_id,
            "record_details": {
                "fileHash": record[0].hex(),
                "creator": record[1],
                "createdAt": record[2],
                "isActive": record[3],
                "creation_transaction": creation_tx
            },
            "chain_of_custody": verification_list,
            "total_verifications": len(verification_list)
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500

@app.route('/deactivate-record', methods=['POST'])
def deactivate_record():
    try:
        data = request.json
        record_id = int(data['recordId'])

        if SEPOLIA:  # D100
            return sepolia_write(contract.functions.deactivateRecord(record_id),
                                 lambda r, h: jsonify({"success": True, "transaction_hash": h.hex(),
                                                       "message": "Record deactivated successfully",
                                                       "gas_used": r.gasUsed}))

        # Build transaction
        gas_config = get_gas_prices()
        nonce = w3.eth.get_transaction_count(account.address, 'pending')
        transaction = contract.functions.deactivateRecord(record_id).build_transaction({
            'from': account.address,
            'gas': gas_config['gas_limit_create'],
            'maxFeePerGas': w3.to_wei(gas_config['max_fee_per_gas_gwei'], 'gwei'),
            'maxPriorityFeePerGas': w3.to_wei(gas_config['max_priority_fee_per_gas_gwei'], 'gwei'),
            'nonce': nonce
            # 'gasPrice': w3.to_wei(GWEI, 'gwei'),
            # 'gas': GAS,
            # 'nonce': w3.eth.get_transaction_count(account.address)
        })
        
        # Sign and send transaction
        signed_txn = w3.eth.account.sign_transaction(transaction, PRIVATE_KEY)
        tx_hash = w3.eth.send_raw_transaction(signed_txn.raw_transaction)
        
        # Wait for confirmation
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
        
        return jsonify({
            "success": True,
            "transaction_hash": tx_hash.hex(),
            "message": "Record deactivated successfully",
            "gas_used": receipt.gasUsed
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": err(e)}), 500


@app.route('/dashboard')
def dashboard():
    return '''
<!DOCTYPE html>
<html lang="en" data-bs-theme="dark">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>PET Dashboard</title>
    <link href="/static/vendor/bootstrap-5.3.0/dist/css/bootstrap.min.css" rel="stylesheet">
    <link href="/static/vendor/bootstrap-icons-1.7.2/font/bootstrap-icons.css" rel="stylesheet">
    <style>
        /* PET (D108): a dark theme in the colours of PET's documents, teal
           #1F6F78 and orange #D9822B, for a projector. System fonts only. */
        :root, [data-bs-theme=dark] {
            --pet-bg: #0e1416;
            --pet-surface: #162024;
            --pet-raised: #1d2a2f;
            --pet-line: #2b3d43;
            --pet-text: #e8eef0;
            --pet-muted: #a9b8bd;
            --pet-teal: #1f6f78;
            --pet-teal-text: #7cc9d1;
            --pet-orange: #d9822b;
            --pet-bad: #f28b82;
            --bs-body-bg: var(--pet-bg);
            --bs-body-color: var(--pet-text);
            --bs-border-color: var(--pet-line);
            --bs-secondary-color: var(--pet-muted);
            --bs-link-color: var(--pet-teal-text);
            --bs-link-color-rgb: 124, 201, 209;
            --bs-link-hover-color: var(--pet-orange);
            --bs-link-hover-color-rgb: 217, 130, 43;
        }
        html { font-size: 18px; }
        body {
            background: var(--pet-bg);
            color: var(--pet-text);
            border-top: 6px solid var(--pet-orange);
            min-height: 100vh;
        }
        .pet-wrap { max-width: 1600px; margin: 0 auto; padding: 22px 28px 40px; }
        .pet-header {
            display: flex; align-items: center; justify-content: space-between;
            gap: 14px 20px; flex-wrap: wrap;
            padding-bottom: 16px; margin-bottom: 22px;
            border-bottom: 2px solid var(--pet-teal);
        }
        .pet-title { display: flex; align-items: center; gap: 16px; margin: 0; font-size: 2rem; font-weight: 700; }
        .pet-mark { display: inline-flex; gap: 5px; }
        .pet-mark span { width: 10px; height: 1.9rem; border-radius: 3px; background: var(--pet-teal); }
        .pet-mark span + span { background: var(--pet-orange); }
        .pet-actions { display: flex; align-items: center; gap: 16px; }
        .pet-updated { color: var(--pet-muted); font-size: 0.9rem; }
        .pet-btn {
            background: var(--pet-teal); color: #ffffff; border: 0; border-radius: 8px;
            padding: 10px 20px; font-size: 1rem; font-weight: 600;
        }
        .pet-btn:hover, .pet-btn:focus-visible { outline: 3px solid var(--pet-orange); outline-offset: 2px; }
        .pet-stats {
            display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
            gap: 14px; margin-bottom: 24px;
        }
        .pet-stat {
            background: var(--pet-surface); border: 1px solid var(--pet-line);
            border-top: 4px solid var(--pet-teal); border-radius: 10px;
            padding: 14px 18px; min-width: 0;
        }
        .pet-stat.accent { border-top-color: var(--pet-orange); }
        .pet-k {
            color: var(--pet-muted); font-size: 0.78rem; font-weight: 700;
            text-transform: uppercase; letter-spacing: 0.08em; margin-bottom: 6px;
        }
        .pet-v { font-size: 1.45rem; font-weight: 700; line-height: 1.25; overflow-wrap: anywhere; }
        .pet-v small { display: block; margin-top: 2px; font-size: 0.9rem; font-weight: 500; color: var(--pet-muted); }
        .pet-stat.accent .pet-v { color: var(--pet-orange); font-size: 2.2rem; line-height: 1.1; }
        .pet-dot {
            display: inline-block; width: 0.7em; height: 0.7em; border-radius: 50%;
            background: var(--pet-teal-text); margin-right: 0.45em;
        }
        .pet-dot.off { background: var(--pet-bad); }
        .pet-mono { font-family: ui-monospace, "Cascadia Mono", Consolas, "Courier New", monospace; }
        .pet-v .pet-mono { font-size: 1.2rem; white-space: nowrap; }
        .pet-note {
            background: var(--pet-surface); border: 1px solid var(--pet-line);
            border-left: 4px solid var(--pet-orange); border-radius: 8px;
            padding: 12px 16px; margin: -8px 0 24px; font-size: 0.95rem;
        }
        .pet-note.bad { border-left-color: var(--pet-bad); }
        .pet-note i { margin-right: 6px; }
        .pet-section {
            display: flex; align-items: baseline; gap: 12px; margin: 0 0 12px;
            font-size: 1.35rem; font-weight: 700; color: var(--pet-teal-text);
        }
        .pet-count { color: var(--pet-muted); font-size: 1rem; font-weight: 500; }
        .pet-rec {
            display: grid; grid-template-columns: auto 1fr auto; gap: 4px 22px; align-items: center;
            grid-template-areas: "id fp side" "id meta side";
            background: var(--pet-surface); border: 1px solid var(--pet-line);
            border-left: 5px solid var(--pet-teal); border-radius: 10px;
            padding: 14px 18px; margin-bottom: 12px;
        }
        .pet-rec.newest { border-left-color: var(--pet-orange); }
        .pet-rec .pet-id {
            grid-area: id; min-width: 2.4ch; text-align: right;
            color: var(--pet-orange); font-size: 1.9rem; font-weight: 800; line-height: 1;
        }
        .pet-fpb { grid-area: fp; min-width: 0; }
        .pet-fp { font-size: 1.05rem; line-height: 1.45; max-width: 32ch; word-break: break-all; }
        .pet-meta { grid-area: meta; color: var(--pet-muted); font-size: 0.9rem; }
        .pet-meta b { color: var(--pet-text); font-weight: 600; }
        .pet-side { grid-area: side; display: flex; flex-direction: column; align-items: flex-end; gap: 10px; }
        .pet-pill {
            display: inline-block; padding: 3px 12px; border-radius: 999px;
            font-size: 0.85rem; font-weight: 700; white-space: nowrap;
        }
        .pet-pill.on { color: var(--pet-teal-text); border: 1px solid var(--pet-teal-text); }
        .pet-pill.off { color: var(--pet-bad); border: 1px solid var(--pet-bad); }
        .pet-ghost {
            background: transparent; color: var(--pet-teal-text); border: 1px solid var(--pet-teal);
            border-radius: 8px; padding: 6px 14px; font-size: 0.9rem; font-weight: 600; white-space: nowrap;
        }
        .pet-ghost:hover, .pet-ghost:focus-visible { color: var(--pet-orange); border-color: var(--pet-orange); }
        .pet-empty {
            background: var(--pet-surface); border: 1px dashed var(--pet-line); border-radius: 10px;
            padding: 34px; text-align: center; color: var(--pet-muted); font-size: 1.1rem;
        }
        .pet-spin { width: 2rem; height: 2rem; color: var(--pet-orange); margin-bottom: 10px; }
        @media (max-width: 640px) {
            .pet-rec { grid-template-columns: auto 1fr; grid-template-areas: "id fp" "id meta" "side side"; }
            .pet-side { flex-direction: row; justify-content: flex-start; }
        }
        .modal-content { background: var(--pet-surface); border: 1px solid var(--pet-line); color: var(--pet-text); }
        .modal-header { border-bottom: 2px solid var(--pet-teal); }
        .modal-title { font-weight: 700; }
        .pet-h { color: var(--pet-teal-text); font-size: 1.05rem; font-weight: 700; margin: 0 0 10px; }
        .pet-kv { width: 100%; border-collapse: collapse; margin-bottom: 22px; }
        .pet-kv th, .pet-kv td { padding: 8px 10px; border-top: 1px solid var(--pet-line); vertical-align: top; text-align: left; }
        .pet-kv tr:first-child th, .pet-kv tr:first-child td { border-top: 0; }
        .pet-kv th { color: var(--pet-muted); font-weight: 600; width: 26%; white-space: nowrap; }
        .pet-kv td { word-break: break-all; }
        .pet-list { width: 100%; border-collapse: collapse; margin-bottom: 8px; font-size: 0.9rem; }
        .pet-list th { background: var(--pet-teal); color: #ffffff; font-size: 0.78rem; text-transform: uppercase; letter-spacing: 0.05em; padding: 8px 10px; }
        .pet-list td { padding: 8px 10px; border-top: 1px solid var(--pet-line); word-break: break-all; }
        .chain-container { display: flex; align-items: center; justify-content: center; flex-wrap: wrap; gap: 8px; margin: 6px 0 22px; }
        .chain-step { padding: 10px 20px; border-radius: 999px; font-weight: 600; min-width: 120px; text-align: center; }
        /* D109: no stage is shown as reached yet, so the reached step's teal
           fill (the timber demo's custody steps) is not used:
        .chain-step.active { background: var(--pet-teal); color: #ffffff; } */
        .chain-step.inactive { background: var(--pet-raised); color: var(--pet-muted); }
        .chain-arrow { color: var(--pet-muted); font-size: 1.3rem; }
    </style>
</head>
<body>
    <div class="pet-wrap">
        <header class="pet-header">
            <h1 class="pet-title"><span class="pet-mark" aria-hidden="true"><span></span><span></span></span>PET Dashboard</h1>
            <div class="pet-actions">
                <span id="updated" class="pet-updated"></span>
                <button class="pet-btn" onclick="refreshData()"><i class="bi bi-arrow-clockwise"></i> Refresh</button>
            </div>
        </header>

        <div id="systemStatus">
            <div class="pet-empty">Loading system status...</div>
        </div>

        <h2 class="pet-section">Records <span id="recordCount" class="pet-count"></span></h2>
        <div id="recordsList">
            <div class="pet-empty"><div class="spinner-border pet-spin" role="status"></div><div>Loading records...</div></div>
        </div>
    </div>

    <!-- Record Detail Modal -->
    <div class="modal fade" id="recordModal" tabindex="-1">
        <div class="modal-dialog modal-xl modal-dialog-scrollable">
            <div class="modal-content">
                <div class="modal-header">
                    <h5 class="modal-title">Record Details</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body" id="recordModalBody">
                    <!-- Content will be loaded dynamically -->
                </div>
            </div>
        </div>
    </div>

    <script src="/static/vendor/bootstrap-5.3.0/dist/js/bootstrap.bundle.min.js"></script>
    <script>
        let recordsData = [];
        let isFirstLoad = true;
        let connected = false;

        // What the chain or the gateway says is shown as text, never as markup.
        function esc(value) {
            const map = {'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'};
            return String(value === undefined || value === null ? '' : value).replace(/[&<>"']/g, c => map[c]);
        }

        function formatAddress(address) {
            const a = String(address || '');
            return a.length > 12 ? a.slice(0, 6) + '...' + a.slice(-4) : a;
        }

        // The fingerprint as the phone shows it: the SHA-256 in hex, no 0x.
        function fingerprint(hash) {
            const h = String(hash || '');
            return h.startsWith('0x') ? h.slice(2) : h;
        }

        function formatTimestamp(timestamp) {
            return new Date(timestamp * 1000).toLocaleString();
        }

        function stat(key, value, sub, cls) {
            return `<div class="pet-stat ${cls || ''}"><div class="pet-k">${key}</div>` +
                `<div class="pet-v">${value}${sub ? `<small>${sub}</small>` : ''}</div></div>`;
        }

        // D109: the timber demo's custody steps (Logger, Trucker, Processor,
        // the reached one picked by the count of verifications) do not apply
        // to PET; kept here, commented out, until PET's own sequence is built.
        // function createChainStatus(verificationCount) {
        //     const steps = ['Logger', 'Trucker', 'Processor'];
        //     let html = '<div class="chain-container">';
        //     for (let i = 0; i < steps.length; i++) {
        //         const isActive = i <= verificationCount;
        //         html += `<div class="chain-step ${isActive ? 'active' : 'inactive'}">${steps[i]}</div>`;
        //         if (i < steps.length - 1) {
        //             html += '<i class="bi bi-arrow-right chain-arrow"></i>';
        //         }
        //     }
        //     html += '</div>';
        //     return html;
        // }

        // D109: PET's four stages, all in the same dark fill: which stage a
        // batch has reached is not shown yet.
        function createStageStatus() {
            const steps = ['Collected', 'Cleaned', 'Stored', 'Planted'];
            let html = '<div class="chain-container">';
            for (let i = 0; i < steps.length; i++) {
                html += `<div class="chain-step inactive">${steps[i]}</div>`;
                if (i < steps.length - 1) {
                    html += '<i class="bi bi-arrow-right chain-arrow"></i>';
                }
            }
            html += '</div>';
            return html;
        }

        async function loadSystemStatus() {
            const box = document.getElementById('systemStatus');
            connected = false;
            try {
                const response = await fetch('/health');
                const data = await response.json();
                connected = !!data.connected;
                // D100: unreachable or restarted: say so, and list nothing.
                if (!data.connected) {
                    box.innerHTML = `<div class="pet-stats">` +
                        stat('Status', '<span class="pet-dot off"></span>Not connected') +
                        stat('Network', esc(data.chain_name || 'N/A'),
                             data.chain_id ? `chain ID ${esc(data.chain_id)}` : '') +
                        `</div><div class="pet-note"><i class="bi bi-exclamation-triangle"></i>${esc(data.message || data.status)}</div>`;
                    return 0;
                }
                // D100: Sepolia Etherscan links (only when the gateway names it);
                // the dashboard itself fetches nothing from Etherscan.
                const ex = data.explorer_url;
                const onEtherscan = (addr, text) => ex ?
                    `<a href="${esc(ex)}/address/${esc(addr)}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${text}</a>` : text;
                const block = Number(data.latest_block);

                box.innerHTML = `<div class="pet-stats">` +
                    stat('Status', '<span class="pet-dot"></span>Connected') +
                    stat('Network', esc(data.chain_name), `chain ID ${esc(data.chain_id)}`) +
                    stat('Total records', esc(data.total_records), '', 'accent') +
                    stat('Latest block', esc(isNaN(block) ? data.latest_block : block.toLocaleString('en-US'))) +
                    stat('Balance', esc(data.eth_balance_formatted || 'N/A')) +
                    stat('Account', onEtherscan(data.account, `<span class="pet-mono">${esc(formatAddress(data.account))}</span>`)) +
                    `</div>` +
                    (ex ? `<div class="pet-note"><i class="bi bi-box-arrow-up-right"></i>View on Sepolia Etherscan:
                        ${onEtherscan(data.contract_address, "PET_Contract and every record's transaction")},
                        ${onEtherscan(data.account, "this gateway's account")}</div>` : '');

                return data.total_records;
            } catch (error) {
                box.innerHTML = `<div class="pet-note bad"><i class="bi bi-exclamation-triangle"></i>Error connecting to blockchain: ${esc(error.message)}</div>`;
                return 0;
            }
        }

        async function loadAllRecords(totalRecords) {
            const previousRecordsData = [...recordsData];
            recordsData = [];

            if (isFirstLoad) {
                // First load: get all records
                for (let i = 1; i <= totalRecords; i++) {
                    try {
                        const custodyResponse = await fetch(`/get-chain-of-custody?recordId=${i}`);
                        const custodyData = await custodyResponse.json();
                        if (custodyData.success) {
                            recordsData.push({id: i, record: custodyData.record_details, custody: custodyData});
                        }
                    } catch (error) {
                        console.error(`Error loading record ${i}:`, error);
                    }
                }
                isFirstLoad = false;
            } else {
                // Later loads: keep inactive records as they were; fetch the
                // active ones again, and any new ones.
                const inactiveRecords = previousRecordsData.filter(item => !item.record.isActive);
                recordsData = [...inactiveRecords];
                const previouslyActiveIds = previousRecordsData
                    .filter(item => item.record.isActive)
                    .map(item => item.id);
                const previousMaxId = previousRecordsData.length > 0 ?
                    Math.max(...previousRecordsData.map(item => item.id)) : 0;
                const recordsToCheck = new Set([
                    ...previouslyActiveIds,
                    ...Array.from({length: Math.max(0, totalRecords - previousMaxId)},
                        (_, i) => previousMaxId + i + 1)
                ]);
                for (const recordId of recordsToCheck) {
                    try {
                        const custodyResponse = await fetch(`/get-chain-of-custody?recordId=${recordId}`);
                        const custodyData = await custodyResponse.json();
                        if (custodyData.success) {
                            recordsData = recordsData.filter(item => item.id !== recordId);
                            recordsData.push({id: recordId, record: custodyData.record_details, custody: custodyData});
                        }
                    } catch (error) {
                        console.error(`Error loading record ${recordId}:`, error);
                    }
                }
            }
            recordsData.sort((a, b) => a.id - b.id);
            renderRecords();
        }

        function renderRecords() {
            const container = document.getElementById('recordsList');
            document.getElementById('recordCount').textContent = recordsData.length ? `${recordsData.length} on the chain, newest first` : '';
            if (recordsData.length === 0) {
                container.innerHTML = connected ? '<div class="pet-empty">No records yet.</div>' :
                    '<div class="pet-empty">No records to show while the chain is not reachable.</div>';
                return;
            }
            const newest = Math.max(...recordsData.map(item => item.id));
            let html = '';
            [...recordsData].reverse().forEach(item => {
                const record = item.record;
                const custody = item.custody;
                html += `
                    <div class="pet-rec ${item.id === newest ? 'newest' : ''}">
                        <div class="pet-id">${item.id}</div>
                        <div class="pet-fpb">
                            <div class="pet-k">SHA-256 fingerprint</div>
                            <div class="pet-fp pet-mono">${esc(fingerprint(record.fileHash))}</div>
                        </div>
                        <div class="pet-side">
                            ${record.isActive ?
                                '<span class="pet-pill on">Active</span>' :
                                '<span class="pet-pill off">Inactive</span>'}
                            <button class="pet-ghost" onclick="showRecordDetail(${item.id})"><i class="bi bi-eye"></i> Details</button>
                        </div>
                        <div class="pet-meta">
                            Created <b>${esc(formatTimestamp(record.createdAt))}</b>
                            &nbsp;&middot;&nbsp; Creator <b class="pet-mono">${esc(formatAddress(record.creator))}</b>
                            &nbsp;&middot;&nbsp; Verifications <b>${esc(custody.total_verifications)}</b>
                        </div>
                    </div>`;
            });
            container.innerHTML = html;
        }

        function showRecordDetail(recordId) {
            const recordData = recordsData.find(r => r.id === recordId);
            if (!recordData) return;
            const record = recordData.record;
            const custody = recordData.custody;
            const last = custody.chain_of_custody.length > 0 ?
                formatTimestamp(custody.chain_of_custody[custody.chain_of_custody.length - 1].timestamp) : 'Never';

            let modalContent = `
                <div class="pet-h">Status</div>
                ${createStageStatus()}
                <div class="pet-h">Record Information</div>
                <table class="pet-kv">
                    <tr><th>Record ID</th><td>${recordId}</td></tr>
                    <tr><th>SHA-256 fingerprint</th><td class="pet-mono">${esc(fingerprint(record.fileHash))}</td></tr>
                    <tr><th>Creator</th><td class="pet-mono">${esc(record.creator)}</td></tr>
                    <tr><th>Created</th><td>${esc(formatTimestamp(record.createdAt))}</td></tr>
                    <tr><th>Status</th><td>${record.isActive ?
                        '<span class="pet-pill on">Active</span>' : '<span class="pet-pill off">Inactive</span>'}</td></tr>
                    <tr><th>Transaction</th><td>${record.creation_transaction ?
                        `<span class="pet-mono">${esc(record.creation_transaction)}</span>` :
                        '<span class="pet-updated">N/A</span>'}</td></tr>
                </table>
                <div class="pet-h">Verification Summary</div>
                <table class="pet-kv">
                    <tr><th>Total Verifications</th><td>${esc(custody.total_verifications)}</td></tr>
                    <tr><th>Last Updated</th><td>${esc(last)}</td></tr>
                </table>`;

            if (custody.chain_of_custody.length > 0) {
                modalContent += `
                    <div class="pet-h">Verification History</div>
                    <table class="pet-list">
                        <thead><tr><th>Step</th><th>Role</th><th>Verifier</th><th>Timestamp</th><th>Remarks</th><th>Transaction</th></tr></thead>
                        <tbody>`;
                custody.chain_of_custody.forEach(verification => {
                    modalContent += `
                        <tr>
                            <td>${esc(verification.step)}</td>
                            <td>${esc(verification.role)}</td>
                            <td class="pet-mono">${esc(formatAddress(verification.verifier))}</td>
                            <td>${esc(formatTimestamp(verification.timestamp))}</td>
                            <td>${verification.remarks ? esc(verification.remarks) : '<em>No remarks</em>'}</td>
                            <td class="pet-mono">${verification.transaction_hash ? esc(verification.transaction_hash) : 'N/A'}</td>
                        </tr>`;
                });
                modalContent += '</tbody></table>';
            } else {
                modalContent += '<div class="pet-note"><i class="bi bi-info-circle"></i>No verifications yet.</div>';
            }

            document.getElementById('recordModalBody').innerHTML = modalContent;
            new bootstrap.Modal(document.getElementById('recordModal')).show();
        }

        async function refreshData() {
            const loadingMessage = isFirstLoad ? 'Loading all records...' : 'Refreshing active records...';
            document.getElementById('recordsList').innerHTML =
                `<div class="pet-empty"><div class="spinner-border pet-spin" role="status"></div><div>${loadingMessage}</div></div>`;

            const totalRecords = await loadSystemStatus();
            if (totalRecords > 0) {
                await loadAllRecords(totalRecords);
            } else {
                recordsData = [];
                renderRecords();
            }
            document.getElementById('updated').textContent = 'Updated ' + new Date().toLocaleTimeString();
        }

        // Load data on page load
        document.addEventListener('DOMContentLoaded', refreshData);
    </script>
</body>
</html>
    '''

if __name__ == '__main__':
    # PET (B1, GW-02): never the debugger, and the loopback only. Under
    # gunicorn, as in the containers, this line is not used.
    app.run(host='127.0.0.1', port=5000, debug=False)