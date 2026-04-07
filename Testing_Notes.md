# Testing Methodology Notes
## Assignment 2 - Blockchain Technologies 2
## Tsybus Nikita

---

## Task 1: Fuzz Testing vs Unit Testing

### Unit Testing

Unit tests are **manually written, deterministic** tests. The developer specifies
exact inputs and expected outputs.

```
test_transfer_reducesBalance()  →  input: 100 ETH, expected: balance -= 100
```

**When to use unit tests:**
- Verifying specific business logic (e.g., the fee is exactly 0.3 %).
- Testing boundary conditions you already know (zero address, zero amount, overflow).
- Documenting intended behaviour as executable specifications.
- When the state space is small enough to enumerate manually.

**Limitations:** A developer can only test scenarios they think of. Bugs hide in
inputs the developer never considered.

---

### Fuzz Testing

Fuzz tests provide a **property** (an assertion that must always hold) and let the
framework generate thousands of random inputs automatically.

```solidity
function testFuzz_transfer(uint256 amount) public {
    amount = bound(amount, 1, INITIAL_SUPPLY);
    vm.prank(alice);
    token.transfer(bob, amount);
    // Property: total supply is conserved
    assertEq(token.totalSupply(), INITIAL_SUPPLY);
}
```

Foundry runs this 1 000+ times (configurable via `fuzz.runs`) with random values of
`amount`, including edge cases it discovers through shrinking.

**When to use fuzz tests:**
- Testing mathematical invariants (k never decreases, supply is conserved).
- Arithmetic-heavy code where off-by-one errors are common.
- Any function accepting numerical inputs from untrusted users (e.g., AMM swap amounts).
- To complement unit tests by exploring the input space beyond manual cases.

**Shrinking:** When Foundry finds a failing input, it automatically reduces it to the
smallest failing case, making debugging easier.

**Summary table:**

| Dimension | Unit Test | Fuzz Test |
|-----------|-----------|-----------|
| Input source | Developer-defined | Auto-generated |
| Coverage | High for known cases | Wide across input space |
| Deterministic? | Yes | Reproducible with seed |
| Best for | Business logic, events | Invariants, arithmetic |
| Foundry command | `forge test` | `forge test` (auto-detected by parameter) |

**Recommendation:** Use unit tests first to document requirements, then fuzz tests
to stress-test properties the unit tests encode. For DeFi contracts, **both are mandatory**.

---

## Task 2: Fork Testing — Benefits and Limitations

### What is Fork Testing?

Fork testing creates a local copy of a live blockchain state and runs tests against
real deployed contracts without spending real funds or requiring a private node.

```solidity
// Pin to a specific block for reproducibility
vm.createSelectFork(vm.envString("ETH_RPC_URL"), 19_000_000);
```

### vm.createSelectFork vs vm.rollFork

| Function | Purpose |
|----------|---------|
| `vm.createSelectFork(url)` | Creates a new fork at the latest block AND switches to it |
| `vm.createSelectFork(url, block)` | Creates a fork pinned to a specific block |
| `vm.createFork(url)` | Creates a fork but does NOT switch (returns fork ID) |
| `vm.selectFork(id)` | Switches to a previously created fork |
| `vm.rollFork(block)` | Moves the current fork to a different block without creating a new one |

`vm.rollFork` is useful for testing behaviour that spans multiple blocks:

```solidity
vm.rollFork(18_500_000);   // rewind
doSomething();
vm.rollFork(18_600_000);   // fast-forward
assertSomethingChanged();
```

### Benefits of Fork Testing

1. **Real contract interactions** — tests run against the actual Uniswap V2, USDC,
   AAVE etc., with real deployed bytecode, storage, and liquidity.
2. **No mocking required** — eliminates mock inaccuracies; your contract must work
   with the real ABI and real state.
3. **Integration testing** — validates your contract alongside the entire DeFi ecosystem.
4. **Reproducibility** — pinning to a block number makes tests deterministic.
5. **Free** — uses `vm.deal`/`vm.prank` to impersonate whales or mint tokens; no real ETH spent.

### Limitations of Fork Testing

1. **RPC dependency** — requires a reliable Ethereum node (Alchemy, Infura, local archive).
   Slow or rate-limited RPCs make the test suite painful to run.
2. **Speed** — fork tests are slower than pure unit tests because every `STATICCALL`
   to an unknown slot fetches data from the RPC endpoint.
3. **Fragility at "latest" block** — tests that run against the latest block may break
   as state changes (e.g., a whale moves funds). Always pin to a specific block in CI.
4. **Mainnet state opacity** — complex inherited state (proxy upgrades, storage layout
   changes) can cause surprising behaviour that is hard to debug.
5. **No coverage for unmined code** — cannot test contracts that haven't been deployed yet.
