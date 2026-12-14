"""PET (D106): the gas caps against what Sepolia's node measured on 10 Nov,
after Glamsterdam (EIP-8037): PET_Contract's deploy 13,218,605 gas, a
first createRecord 575,536 and a later one 476,839. Runs in the gateway
image with no network:
  docker run --rm --network none --entrypoint python \\
      -v <this folder>:/t:ro pet/gateway:dev-amd64 -I /t/test_deploy_gas.py
One PASS or FAIL per line; exits 1 if anything fails."""
import sys

sys.path.insert(0, "/app")
import deploy_sepolia  # noqa: E402
import sepolia  # noqa: E402

fails = 0


def check(what, fn, want):
    global fails
    try:
        got = fn()
    except sepolia.Refused as e:
        got = "refused (%s)" % e
    ok = got == want if want != "refused" else str(got).startswith("refused")
    print("%s %s: %s" % ("PASS" if ok else "FAIL", what, got))
    fails += 0 if ok else 1


check("the cap is the network's per-transaction maximum, 2**24",
      lambda: deploy_sepolia.DEPLOY_GAS_MAX, 2 ** 24)
check("the deploy as measured on 10 Nov passes, with the 1.25 margin",
      lambda: sepolia.gas_for(13_218_605, deploy_sepolia.DEPLOY_GAS_MAX), 16_523_256)
check("a deploy that would need more than 2**24 with the margin is refused",
      lambda: sepolia.gas_for(13_500_000, deploy_sepolia.DEPLOY_GAS_MAX), "refused")
check("a first record as measured passes the write cap",
      lambda: sepolia.gas_for(575_536), 719_420)
check("a later record as measured passes the write cap",
      lambda: sepolia.gas_for(476_839), 596_048)
print("test_deploy_gas: %d failed" % fails)
sys.exit(1 if fails else 0)
