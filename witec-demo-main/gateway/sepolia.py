"""PET (D99, D100; Corrections 3.41, 3.44): Sepolia's side of the gateway,
used only with PET_CHAIN=sepolia; with Hardhat (the default) nothing here
runs. Shared by server.py and deploy_sepolia.py.

D100: the minimal version. Kept: the start-up guard (the one named access
point over HTTPS; chain 11155111; PET_Contract's code at the address; the
deploy block final; the key's account named in the settings and none of
Hardhat's; the balance), the 20 s receipt wait, fees and gas from the node
under a ceiling, the gateway's own nonce count, and "unreachable" kept
apart from "restarted" (server.py). Left out: gunicorn's threads, a link
to each record's transaction, the Mac's update (Corrections 3.44).
"""
import os
import sys
from decimal import Decimal, InvalidOperation

from web3 import Web3

CHAIN_ID = 11155111
# The access points (D100, a and f): the host's settings name one, and the
# gateway contacts that one and nothing else. Alchemy's key goes in an
# Authorization header, never in the URL (Corrections 3.41, 2).
ACCESS_POINTS = {
    "alchemy": ("https://eth-sepolia.g.alchemy.com/v2", True),
    "publicnode": ("https://ethereum-sepolia-rpc.publicnode.com", False),
}
# Hardhat's twenty published test accounts (its default mnemonic): their
# keys are public, so bots empty them on any public chain. The test checks
# this list against a Hardhat node's own eth_accounts.
HARDHAT_ACCOUNTS = {a.lower() for a in (
    "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266", "0x70997970C51812dc3A010C7d01b50e0d17dc79C8",
    "0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", "0x90F79bf6EB2c4f870365E785982E1f101E93b906",
    "0x15d34AAf54267DB7D7c367839AAf71A00a2C6A65", "0x9965507D1a55bcC2695C58ba16FB37d819B0A4dc",
    "0x976EA74026E726554dB657fA54763abd0C3a0aa9", "0x14dC79964da2C08b23698B3D3cc7Ca32193d9955",
    "0x23618e81E3f5cdF7f54C3d65f7FBc0aBf5B21E8f", "0xa0Ee7A142d267C1f36714E4a8F75612F20a79720",
    "0xBcd4042DE499D14e55001CcbB24a551F3b954096", "0x71bE63f3384f5fb98995898A86B02Fb2426c5788",
    "0xFABB0ac9d68B0B445fB7357272Ff202C5651694a", "0x1CBd3b2770909D4e10f157cABC84C7264073C9Ec",
    "0xdF3e18d64BC6A983f673Ab319CCaE4f1a57C7097", "0xcd3B766CCDd6AE721141F452C550Ca635964ce71",
    "0x2546BcD3c84621e976D8185a91A922aE77ECEc30", "0xbDA5747bFD65F08deb54cb465eB87D40e51B197E",
    "0xdD2FD4581271e230360230F9337D5c0430Bf44C0", "0x8626f6940E2eb28930eFb4CeF49B2d1F2C9C1199",
)}
RECEIPT_WAIT_S = 20     # under the phone's 30 s read timeout (Corrections 3.41, 6a)
RECEIPT_POLL_S = 1.0
REQUEST_TIMEOUT_S = 10
GAS_MARGIN = Decimal("1.25")
GAS_LIMIT_MAX = 1_000_000  # a write's gas, at most (Glamsterdam's costs: 3.41)


class Refused(Exception):
    """A write refused before anything was signed: nothing sent (HTTP 409)."""


def die(why):
    sys.exit("PET: %s: refusing to start" % why)


class Settings:
    """Sepolia's settings, from the environment compose.yaml sets from the
    host's settings and the secrets file."""

    def __init__(self, env=os.environ):
        self.rpc = env.get("PET_SEPOLIA_RPC", "")
        if self.rpc not in ACCESS_POINTS:
            die("PET_SEPOLIA_RPC is %r, not one of %s" % (self.rpc, ", ".join(sorted(ACCESS_POINTS))))
        self.url, needs_key = ACCESS_POINTS[self.rpc]
        self.host = self.url.split("/")[2]
        self.rpc_key = env.get("PET_SEPOLIA_RPC_KEY", "") if needs_key else ""
        if needs_key and len(self.rpc_key) < 16:
            die("no access point key for %s (PET_SEPOLIA_RPC_KEY in the secrets file)" % self.rpc)
        self.account = env.get("PET_SEPOLIA_ACCOUNT", "")
        if not Web3.is_address(self.account):
            die("PET_SEPOLIA_ACCOUNT is not an address: %r" % self.account)
        try:
            self.ceiling_wei = int(Decimal(env.get("PET_SEPOLIA_MAX_FEE_GWEI", "")) * 10 ** 9)
            self.min_balance_wei = int(Decimal(env.get("PET_SEPOLIA_MIN_BALANCE", "")) * 10 ** 18)
        except InvalidOperation:
            die("PET_SEPOLIA_MAX_FEE_GWEI and PET_SEPOLIA_MIN_BALANCE must be numbers")
        if self.ceiling_wei <= 0 or self.min_balance_wei <= 0:
            die("PET_SEPOLIA_MAX_FEE_GWEI and PET_SEPOLIA_MIN_BALANCE must be above 0")
        self.explorer = env.get("PET_EXPLORER_URL", "").rstrip("/")
        if self.explorer and not self.explorer.startswith("https://"):
            die("PET_EXPLORER_URL is not https: %r" % self.explorer)

    def provider(self):
        kwargs = {"timeout": REQUEST_TIMEOUT_S}
        if self.rpc_key:
            kwargs["headers"] = {"Authorization": "Bearer " + self.rpc_key}
        return Web3(Web3.HTTPProvider(self.url, request_kwargs=kwargs))

    def redact(self, text):
        """An error text, the access point's key never in it (3.41, 2)."""
        text = str(text)
        return text.replace(self.rpc_key, "<key>") if self.rpc_key else text


def key_account(key):
    """The account of a private key, checked for form first, so that an odd
    value never reaches an error message."""
    k = key[2:] if key.startswith("0x") else key
    if len(k) != 64 or any(c not in "0123456789abcdefABCDEF" for c in k):
        die("the Sepolia key (PET_SEPOLIA_PRIVATE_KEY) is not 32 bytes of hex")
    from eth_account import Account
    return Account.from_key("0x" + k)


def check_account(address, s):
    if address.lower() in HARDHAT_ACCOUNTS:
        die("the key's account %s is one of Hardhat's published test accounts" % address)
    if address.lower() != s.account.lower():
        die("the key's account %s is not PET_SEPOLIA_ACCOUNT %s" % (address, s.account))


def code_hash(code):
    """keccak-256 of contract code (bytes, or 0x hex), as 0x hex."""
    if isinstance(code, str):
        code = bytes.fromhex(code[2:] if code.startswith("0x") else code)
    return Web3.to_hex(Web3.keccak(bytes(code)))


def fees(w3, s):
    """(maxFeePerGas, maxPriorityFeePerGas) from the node, the fee capped at
    the ceiling; Refused when even the base fee and the tip exceed it."""
    base = w3.eth.get_block("latest")["baseFeePerGas"]
    tip = w3.eth.max_priority_fee
    if base + tip > s.ceiling_wei:
        raise Refused("the network's fee, %.3f gwei, is above the ceiling of %.3f gwei"
                      % ((base + tip) / 1e9, s.ceiling_wei / 1e9))
    return min(2 * base + tip, s.ceiling_wei), tip


def gas_for(estimate, limit=GAS_LIMIT_MAX):
    g = int(Decimal(estimate) * GAS_MARGIN)
    if g > limit:
        raise Refused("the write needs %d gas, above the limit of %d" % (g, limit))
    return g


class Nonces:
    """The gateway's own next nonce: an access point behind a load balancer
    may answer an old pending count just after a send (3.41, 6b)."""

    def __init__(self):
        self.next = None

    def take(self, w3, address):
        chain = w3.eth.get_transaction_count(address, "pending")
        return chain if self.next is None else max(self.next, chain)

    def sent(self, n):
        self.next = n + 1

    def reset(self):
        self.next = None
