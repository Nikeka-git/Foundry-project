# Assignment 2 - Advanced Testing & DeFi AMM
## Blockchain Technologies 2
## Tsybus Nikita

---

## Project Structure

```
foundry-project/
├── foundry.toml                   # Foundry configuration
├── src/
│   ├── MyToken.sol                # ERC-20 token (Task 1)
│   ├── LPToken.sol                # LP token for AMM
│   └── AMM.sol                    # Constant-product AMM (Task 3)
├── test/
│   ├── MyToken.t.sol              # Unit + fuzz + invariant tests (Task 1)
│   ├── ForkTest.t.sol             # Mainnet fork tests (Task 2)
│   └── AMM.t.sol                  # AMM test suite — 15+ tests (Task 3)
├── script/
│   └── Deploy.s.sol               # Deployment script
├── AMM_Mathematical_Analysis.md  # Task 4 — 3-page technical analysis
└── Testing_Notes.md               # Task 1 & 2 written explanations
```

---

## Installation

### 1. Install Foundry

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

Verify:
```bash
forge --version   # should print forge x.y.z
cast --version
anvil --version
```

### 2. Install dependencies (OpenZeppelin — optional, not required for this project)

This project uses no external dependencies. All contracts are self-contained.

If you want to add OpenZeppelin later:
```bash
forge install OpenZeppelin/openzeppelin-contracts
```

### 3. Set up environment variables

Create a `.env` file in the project root:

```bash
# Required for Task 2 fork tests only
ETH_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY

# Required for deployment
PRIVATE_KEY=0xYOUR_PRIVATE_KEY
```

Get a free Alchemy key at https://www.alchemy.com

---

## Running Tests

### Task 1 — Unit, Fuzz, and Invariant Tests

```bash
cd foundry-project

# Run all tests
forge test -vvv

# Run only MyToken tests
forge test --match-contract MyTokenTest -vvv

# Run only invariant tests
forge test --match-contract MyTokenInvariantTest -vvv

# Run with more fuzz iterations
forge test --fuzz-runs 10000 -vvv
```

### Task 2 — Fork Tests

```bash
# Requires ETH_RPC_URL to be set
source .env
forge test --match-contract ForkTest --fork-url $ETH_RPC_URL -vvv
```

### Task 3 — AMM Tests

```bash
forge test --match-contract AMMTest -vvv
```

### Coverage Report

```bash
forge coverage
# or for a detailed HTML report:
forge coverage --report lcov
genhtml lcov.info --output-dir coverage/
```

### Gas Report

```bash
forge test --gas-report
```

---

## Deployment

### Local (Anvil)

```bash
# Start local node
anvil

# In another terminal
source .env
forge script script/Deploy.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --private-key $PRIVATE_KEY \
  --broadcast -vvv
```

### Sepolia Testnet

```bash
source .env
forge script script/Deploy.s.sol \
  --rpc-url https://eth-sepolia.g.alchemy.com/v2/YOUR_KEY \
  --private-key $PRIVATE_KEY \
  --broadcast --verify -vvv
```

---

## Test Summary

### MyToken (Task 1) — 15 tests

| Test | Type | Description |
|------|------|-------------|
| test_mint_increasesTotalSupply | Unit | Mint increases supply |
| test_mint_updatesRecipientBalance | Unit | Balance updated |
| test_mint_revertsForZeroAddress | Unit | Zero address guard |
| test_mint_revertsForZeroAmount | Unit | Zero amount guard |
| test_mint_revertsForNonOwner | Unit | Access control |
| test_transfer_reducesBalance | Unit | Balance arithmetic |
| test_transfer_revertsOnInsufficientBalance | Unit | Underflow guard |
| test_transfer_revertsToZeroAddress | Unit | Zero address guard |
| test_transfer_revertsZeroAmount | Unit | Zero amount guard |
| test_approve_setsAllowance | Unit | Allowance storage |
| test_transferFrom_happyPath | Unit | Delegated transfer |
| test_transferFrom_revertsInsufficientAllowance | Unit | Allowance guard |
| test_transferFrom_maxAllowanceNotDecremented | Unit | Max uint256 special case |
| test_burn_decreasesTotalSupply | Unit | Burn reduces supply |
| test_burn_revertsInsufficientBalance | Unit | Underflow guard |
| testFuzz_transfer | **Fuzz** | Supply conserved (1000 random inputs) |
| testFuzz_approveAndTransferFrom | **Fuzz** | Allowance arithmetic |
| testFuzz_mint | **Fuzz** | Supply monotonically grows |
| invariant_totalSupplyMatchesGhostAccounting | **Invariant** | Supply = mints - burns |
| invariant_noBalanceExceedsTotalSupply | **Invariant** | No address > totalSupply |

### ForkTest (Task 2) — 3 tests
- USDC total supply > 1 billion
- USDC/DAI pair exists in Uniswap V2 factory
- DAI → USDC swap executes successfully

### AMMTest (Task 3) — 17 tests
- First/second liquidity provision
- Partial and full removal
- Swap A→B and B→A
- k invariant check
- Slippage protection (swap + remove)
- Edge cases (zero, invalid token, no liquidity, large swap)
- Cumulative k growth
- Fuzz: k never decreases
- Fuzz: output never exceeds reserve

---

## Documents

- `AMM_Mathematical_Analysis.md` — Task 4 (3 pages): constant-product derivation,
  fee effect on k, impermanent loss derivation + 2× example, price impact formula,
  comparison to Uniswap V2.

- `Testing_Notes.md` — Task 1 & 2 written explanations: fuzz vs unit testing,
  vm.createSelectFork vs vm.rollFork, fork testing benefits and limitations.
