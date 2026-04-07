# AMM Mathematical Analysis
## Task 4 - Blockchain Technologies 2, Assignment 2
## Tsybus Nikita

---

## 1. Constant Product Formula: Derivation and Intuition

### 1.1 The Invariant

A constant-product AMM maintains one invariant at all times:

```
x · y = k
```

where `x` is the reserve of token A, `y` is the reserve of token B, and `k` is a constant.

**Why does this work as a price mechanism?**

Suppose a trader wants to buy `Δy` units of token B by depositing `Δx` units of token A.
After the trade the invariant must hold:

```
(x + Δx)(y - Δy) = k = x · y
```

Expanding and solving for Δy:

```
x·y - x·Δy + Δx·y - Δx·Δy = x·y
      -x·Δy + Δx·y - Δx·Δy = 0
                         Δy = (Δx · y) / (x + Δx)
```

This formula automatically adjusts the price in response to trade size:
- Small trades (Δx << x) → price ≈ y/x (the spot price).
- Large trades → diminishing returns; the curve asymptotically approaches the axes,
  guaranteeing the pool never fully runs out of either token.

### 1.2 Spot Price

The marginal (spot) price of token A in terms of token B is the derivative dy/dx:

```
P_A = -dy/dx = y / x
```

This is only realised for infinitesimally small trades; any finite trade pays a premium
called **price impact** (see Section 4).

---

## 2. Effect of the 0.3 % Fee on the Invariant k

### 2.1 Fee Mechanics

A 0.3 % fee is applied to every swap. In practice, only 99.7 % of the input amount
participates in the constant-product calculation:

```
amountInWithFee = amountIn × 997          (integer representation)

amountOut = (amountInWithFee × reserveOut)
            / (reserveIn × 1000 + amountInWithFee)
```

### 2.2 Why k Grows After Each Swap

Because the fee-adjusted input `amountIn × 0.997` is used to compute `amountOut`,
but the **full** `amountIn` is added to the reserve, the post-swap product satisfies:

```
(x + Δx)(y - Δy) > x · y      ⟺      k_new > k_old
```

**Proof sketch.**  Let f = 0.997 (fee factor). Define effective input = f·Δx.

```
Δy = (f·Δx · y) / (x + f·Δx)

k_new = (x + Δx)(y - Δy)
      = (x + Δx) · y · x / (x + f·Δx)      [substitute Δy]

Since Δx > f·Δx  ⟹  x + Δx > x + f·Δx
⟹  k_new > x·y = k_old   ✓
```

### 2.3 Consequence for LPs

Every swap leaves slightly more value in the pool than the invariant demands.
This surplus accrues to liquidity providers as **trading fees**, embedded directly
in the ever-growing `k`. LPs capture fees when they call `removeLiquidity` and
receive proportional shares of the larger reserves.

---

## 3. Impermanent Loss

### 3.1 Definition

Impermanent loss (IL) is the difference between the value of tokens held passively
and the value of the same tokens inside an AMM pool, after a relative price change.

### 3.2 Derivation

Let the initial price of token A (in terms of token B) be `P₀ = y₀/x₀`.
After a price change the new market price is `P₁ = r · P₀` (r is the price ratio).

For the pool to reflect the new price, arbitrageurs trade until:

```
y_new / x_new = P₁   and   x_new · y_new = k = x₀ · y₀
```

Solving these two equations:

```
x_new = x₀ / √r
y_new = y₀ · √r
```

**Value inside the pool** (in terms of token B):

```
V_pool = x_new · P₁ + y_new
       = (x₀/√r) · (r·P₀) + y₀·√r
       = x₀·P₀·√r + y₀·√r
       = 2·y₀·√r          [since x₀·P₀ = y₀]
```

**Value if held passively (HODL)**:

```
V_hodl = x₀ · P₁ + y₀
       = x₀·r·P₀ + y₀
       = y₀·r + y₀
       = y₀(r + 1)
```

**Impermanent loss**:

```
IL = V_pool / V_hodl - 1 = (2√r) / (r + 1) - 1
```

### 3.3 Numerical Example: 2× Price Change

Let r = 2 (token A doubles in price against token B).

```
IL = (2·√2) / (2 + 1) - 1
   = 2.8284 / 3 - 1
   = 0.9428 - 1
   = −0.0572
```

**IL ≈ −5.72 %**

An LP loses approximately 5.72 % of value compared to simply holding the same
tokens outside the pool during a 2× price movement.

| Price Ratio r | IL       |
|---------------|----------|
| 1.25×         | −0.6 %   |
| 1.5×          | −2.0 %   |
| 2×            | −5.72 %  |
| 4×            | −20.0 %  |
| 10×           | −42.5 %  |

IL is "impermanent" because if the price reverts to P₀ (r = 1), the formula gives
IL = 0 — the LP recovers fully. It only becomes a realised loss upon withdrawal at r ≠ 1.

---

## 4. Price Impact as a Function of Trade Size

### 4.1 Definition

Price impact measures how much a trade moves the effective price relative to the
pre-trade spot price.

### 4.2 Formula

For a trade of size Δx (without fee for clarity):

```
Spot price before:  P_spot = y / x
Execution price:    P_exec = Δy / Δx = y / (x + Δx)    [from the AMM formula]

Price impact = (P_exec - P_spot) / P_spot = -Δx / (x + Δx)
```

In percentage terms:

```
Impact (%) = Δx / (x + Δx) × 100
```

### 4.3 Examples (assuming x = 100 000 tokens)

| Trade size Δx | Impact |
|---------------|--------|
| 100           | 0.10 % |
| 1 000         | 0.99 % |
| 10 000        | 9.09 % |
| 50 000        | 33.3 % |

Price impact grows non-linearly. Trades exceeding ~1 % of pool reserves already
incur meaningful slippage, which is why the `minAmountOut` (slippage protection)
parameter is essential in production.

---

## 5. Comparison to Uniswap V2: Missing Features

Our AMM implements the core Uniswap V2 mechanics correctly. The table below
highlights what Uniswap V2 includes that our implementation omits.

| Feature | Uniswap V2 | Our AMM |
|---------|------------|---------|
| MINIMUM_LIQUIDITY burn (dead shares) | 1 000 LP units locked | Implemented |
| Constant-product swap with 0.3 % fee | Yes | Implemented |
| LP token (ERC-20) | Yes | Implemented |
| Slippage / deadline protection | Yes | Implemented |
| Flash swaps | Borrow first, repay in same tx | Not implemented |
| Price accumulators (TWAP oracle) | Cumulative price storage | Not implemented |
| Protocol fee switch (1/6 of 0.3 %) | Governance-controlled | Not implemented |
| `sync()` / `skim()` for reserve drift | Corrects ERC-20 rebases | Not implemented |
| Re-entrancy lock (`lock` modifier) | Yes | Not implemented |
| Pair factory & router | Separate contracts | Single monolithic contract |
| permit() (EIP-2612 gasless approvals) | On the LP token | Not implemented |

### Key missing items explained

**Flash swaps** allow a user to borrow any amount of tokens from the pool within
a single transaction, as long as the loan is repaid (plus fee) by the end of that
transaction. They enable arbitrage and liquidations without upfront capital.

**TWAP oracle** stores cumulative prices over time so that external contracts can
derive a time-weighted average price resistant to manipulation within a single block.

**Re-entrancy lock** prevents malicious ERC-777 or callback-bearing tokens from
calling back into the AMM mid-execution, which could drain reserves.

---

## Conclusion

The constant-product formula `x·y = k` is an elegant mechanism that achieves
continuous liquidity for any trade size while pricing each marginal unit fairly.
The 0.3 % fee is the incentive layer that makes providing liquidity profitable,
growing `k` monotonically after every swap. The main risks for liquidity providers —
impermanent loss and price impact — can be quantified precisely using the formulas
derived above, allowing participants to make informed decisions about capital deployment.
