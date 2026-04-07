// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./LPToken.sol";

interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/**
 * @title AMM
 * @notice Constant-product Automated Market Maker: x * y = k
 *         Swap fee: 0.3% (997/1000)
 *
 * Key formulas
 * ────────────
 *  getAmountOut  : amountOut = (amountIn * 997 * reserveOut)
 *                              / (reserveIn * 1000 + amountIn * 997)
 *
 *  addLiquidity  : lpShares = min(amountA/reserveA, amountB/reserveB) * totalSupply
 *                  (first deposit: sqrt(amountA * amountB) — simplified to amountA here
 *                   for clarity; a production AMM would use the geometric mean)
 *
 *  removeLiquidity: amountA = lpAmount * reserveA / totalSupply
 *                   amountB = lpAmount * reserveB / totalSupply
 */
contract AMM {
    // State
    IERC20  public immutable tokenA;
    IERC20  public immutable tokenB;
    LPToken public immutable lpToken;

    uint256 public reserveA;
    uint256 public reserveB;

    uint256 private constant FEE_NUMERATOR   = 997;
    uint256 private constant FEE_DENOMINATOR = 1000;
    uint256 private constant MINIMUM_LIQUIDITY = 1_000; // burned on first deposit

    // Events
    event LiquidityAdded(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 lpMinted
    );
    event LiquidityRemoved(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 lpBurned
    );
    event Swap(
        address indexed trader,
        address indexed tokenIn,
        uint256 amountIn,
        uint256 amountOut
    );

    // Errors
    error ZeroAmount();
    error ZeroAddress();
    error InsufficientLiquidity();
    error SlippageExceeded(uint256 amountOut, uint256 minAmountOut);
    error InvalidToken();
    error ImbalancedDeposit();

    // Constructor
    constructor(address _tokenA, address _tokenB) {
        if (_tokenA == address(0) || _tokenB == address(0)) revert ZeroAddress();
        tokenA  = IERC20(_tokenA);
        tokenB  = IERC20(_tokenB);
        lpToken = new LPToken(address(this));
    }

    // Liquidity 

    /**
     * @notice Deposit tokenA and tokenB, receive LP tokens.
     * @param amountADesired   Amount of tokenA to deposit.
     * @param amountBDesired   Amount of tokenB to deposit.
     * @param amountAMin       Minimum tokenA accepted (slippage guard).
     * @param amountBMin       Minimum tokenB accepted (slippage guard).
     * @return lpMinted        LP tokens issued to the caller.
     */
    function addLiquidity(
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin
    ) external returns (uint256 lpMinted) {
        if (amountADesired == 0 || amountBDesired == 0) revert ZeroAmount();

        uint256 amountA;
        uint256 amountB;
        uint256 _totalSupply = lpToken.totalSupply();

        if (_totalSupply == 0) {
            amountA = amountADesired;
            amountB = amountBDesired;
            lpMinted = _sqrt(amountA * amountB) - MINIMUM_LIQUIDITY;
            // Lock minimum liquidity permanently (send to address(1))
            lpToken.mint(address(1), MINIMUM_LIQUIDITY);
        } else {
            // Proportional deposit
            uint256 amountBOptimal = (amountADesired * reserveB) / reserveA;
            if (amountBOptimal <= amountBDesired) {
                if (amountBOptimal < amountBMin) revert ImbalancedDeposit();
                amountA = amountADesired;
                amountB = amountBOptimal;
            } else {
                uint256 amountAOptimal = (amountBDesired * reserveA) / reserveB;
                if (amountAOptimal < amountAMin) revert ImbalancedDeposit();
                amountA = amountAOptimal;
                amountB = amountBDesired;
            }
            uint256 shareA = (amountA * _totalSupply) / reserveA;
            uint256 shareB = (amountB * _totalSupply) / reserveB;
            lpMinted = shareA < shareB ? shareA : shareB;
        }

        if (lpMinted == 0) revert InsufficientLiquidity();

        tokenA.transferFrom(msg.sender, address(this), amountA);
        tokenB.transferFrom(msg.sender, address(this), amountB);

        reserveA += amountA;
        reserveB += amountB;

        lpToken.mint(msg.sender, lpMinted);

        emit LiquidityAdded(msg.sender, amountA, amountB, lpMinted);
    }

    /**
     * @notice Burn LP tokens and receive proportional tokenA + tokenB back.
     * @param lpAmount     Amount of LP tokens to burn.
     * @param amountAMin   Minimum tokenA expected (slippage guard).
     * @param amountBMin   Minimum tokenB expected (slippage guard).
     */
    function removeLiquidity(
        uint256 lpAmount,
        uint256 amountAMin,
        uint256 amountBMin
    ) external returns (uint256 amountA, uint256 amountB) {
        if (lpAmount == 0) revert ZeroAmount();

        uint256 _totalSupply = lpToken.totalSupply();
        amountA = (lpAmount * reserveA) / _totalSupply;
        amountB = (lpAmount * reserveB) / _totalSupply;

        if (amountA < amountAMin) revert SlippageExceeded(amountA, amountAMin);
        if (amountB < amountBMin) revert SlippageExceeded(amountB, amountBMin);

        lpToken.burn(msg.sender, lpAmount);

        reserveA -= amountA;
        reserveB -= amountB;

        tokenA.transfer(msg.sender, amountA);
        tokenB.transfer(msg.sender, amountB);

        emit LiquidityRemoved(msg.sender, amountA, amountB, lpAmount);
    }

    // Swap

    /**
     * @notice Swap an exact amount of one token for the other.
     * @param tokenIn_      Address of input token (must be tokenA or tokenB).
     * @param amountIn      Amount of tokenIn to swap.
     * @param minAmountOut  Minimum output amount (slippage protection).
     * @return amountOut    Amount of output token received.
     */
    function swap(
        address tokenIn_,
        uint256 amountIn,
        uint256 minAmountOut
    ) external returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        if (tokenIn_ != address(tokenA) && tokenIn_ != address(tokenB))
            revert InvalidToken();

        bool isTokenA = tokenIn_ == address(tokenA);

        (uint256 reserveIn, uint256 reserveOut) = isTokenA
            ? (reserveA, reserveB)
            : (reserveB, reserveA);

        amountOut = getAmountOut(amountIn, reserveIn, reserveOut);

        if (amountOut < minAmountOut)
            revert SlippageExceeded(amountOut, minAmountOut);
        if (amountOut == 0 || amountOut >= reserveOut)
            revert InsufficientLiquidity();

        // Transfer in
        IERC20(tokenIn_).transferFrom(msg.sender, address(this), amountIn);

        // Update reserves and transfer out
        if (isTokenA) {
            reserveA += amountIn;
            reserveB -= amountOut;
            tokenB.transfer(msg.sender, amountOut);
        } else {
            reserveB += amountIn;
            reserveA -= amountOut;
            tokenA.transfer(msg.sender, amountOut);
        }

        emit Swap(msg.sender, tokenIn_, amountIn, amountOut);
    }

    // View helpers

    /**
     * @notice Calculate output amount for a given input using x*y=k with 0.3% fee.
     *         amountOut = (amountIn * 997 * reserveOut)
     *                     / (reserveIn * 1000 + amountIn * 997)
     */
    function getAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut
    ) public pure returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        if (reserveIn == 0 || reserveOut == 0) revert InsufficientLiquidity();

        uint256 amountInWithFee = amountIn * FEE_NUMERATOR;
        uint256 numerator       = amountInWithFee * reserveOut;
        uint256 denominator     = (reserveIn * FEE_DENOMINATOR) + amountInWithFee;
        amountOut = numerator / denominator;
    }

    /// @notice Return current spot price of tokenA in terms of tokenB (scaled 1e18).
    function getPrice() external view returns (uint256) {
        if (reserveA == 0) revert InsufficientLiquidity();
        return (reserveB * 1e18) / reserveA;
    }

    // Internal

    /// @dev Babylonian integer square root.
    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
