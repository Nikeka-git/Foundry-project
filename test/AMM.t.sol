// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/AMM.sol";
import "../src/LPToken.sol";
import "../src/MyToken.sol";

/**
 * @title AMMTest
 * @notice Complete test suite for the AMM contract.
 *         Covers addLiquidity, removeLiquidity, swap (both directions),
 *         slippage protection, edge cases, and fuzz testing.
 */
contract AMMTest is Test {
    AMM      public amm;
    MyToken  public tokenA;
    MyToken  public tokenB;
    LPToken  public lp;

    address owner   = address(this);
    address alice   = makeAddr("alice");
    address bob     = makeAddr("bob");
    address charlie = makeAddr("charlie");

    uint256 constant INITIAL  = 1_000_000 ether;
    uint256 constant LIQ_A    = 100_000 ether;
    uint256 constant LIQ_B    = 100_000 ether;

    // helpers 

    function _mintAndApprove(address user, uint256 amtA, uint256 amtB) internal {
        if (amtA > 0) tokenA.mint(user, amtA);
        if (amtB > 0) tokenB.mint(user, amtB);

        vm.startPrank(user);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();
    }

    function _addLiquidity(address user, uint256 amtA, uint256 amtB)
        internal
        returns (uint256 lpMinted)
    {
        _mintAndApprove(user, amtA, amtB);
        vm.prank(user);
        lpMinted = amm.addLiquidity(amtA, amtB, 0, 0);
    }

    // setUp 

    function setUp() public {
        tokenA = new MyToken("TokenA", "TKA", 18);
        tokenB = new MyToken("TokenB", "TKB", 18);
        amm    = new AMM(address(tokenA), address(tokenB));
        lp     = amm.lpToken();
    }

    //  1. addLiquidity — first provider

    function test_addLiquidity_firstProvider_receivesLP() public {
        uint256 lpMinted = _addLiquidity(alice, LIQ_A, LIQ_B);
        assertGt(lpMinted, 0, "LP minted must be > 0");
        assertEq(lp.balanceOf(alice), lpMinted);
    }

    function test_addLiquidity_firstProvider_reservesUpdated() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        assertEq(amm.reserveA(), LIQ_A);
        assertEq(amm.reserveB(), LIQ_B);
    }

    function test_addLiquidity_emitsEvent() public {
        _mintAndApprove(alice, LIQ_A, LIQ_B);
        vm.prank(alice);
        vm.expectEmit(true, false, false, false);
        emit AMM.LiquidityAdded(alice, LIQ_A, LIQ_B, 0); 
        amm.addLiquidity(LIQ_A, LIQ_B, 0, 0);
    }

    //  2. addLiquidity — subsequent providers

    function test_addLiquidity_secondProvider_proportional() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);

        uint256 lpBob = _addLiquidity(bob, LIQ_A / 2, LIQ_B / 2);
        assertGt(lpBob, 0);

        assertEq(amm.reserveA(), LIQ_A + LIQ_A / 2);
        assertEq(amm.reserveB(), LIQ_B + LIQ_B / 2);
    }

    function test_addLiquidity_revertsOnZeroAmount() public {
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.addLiquidity(0, LIQ_B, 0, 0);
    }

    //  3. removeLiquidity — partial

    function test_removeLiquidity_partial() public {
        uint256 lpMinted = _addLiquidity(alice, LIQ_A, LIQ_B);

        uint256 half = lpMinted / 2;
        vm.startPrank(alice);
        lp.approve(address(amm), half);
        (uint256 outA, uint256 outB) = amm.removeLiquidity(half, 0, 0);
        vm.stopPrank();

        assertGt(outA, 0);
        assertGt(outB, 0);
        assertEq(lp.balanceOf(alice), lpMinted - half);
    }

    //  4. removeLiquidity — full withdrawal

    function test_removeLiquidity_full() public {
        uint256 lpMinted = _addLiquidity(alice, LIQ_A, LIQ_B);

        vm.startPrank(alice);
        lp.approve(address(amm), lpMinted);
        amm.removeLiquidity(lpMinted, 0, 0);
        vm.stopPrank();

        assertEq(lp.balanceOf(alice), 0);
        assertGt(amm.reserveA(), 0);
    }

    function test_removeLiquidity_revertsOnZeroLP() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        vm.prank(alice);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.removeLiquidity(0, 0, 0);
    }

    //  5. swap — tokenA → tokenB

    function test_swap_aToB() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);

        uint256 swapAmt = 1_000 ether;
        _mintAndApprove(bob, swapAmt, 0);

        uint256 expectedOut = amm.getAmountOut(swapAmt, LIQ_A, LIQ_B);

        vm.prank(bob);
        uint256 out = amm.swap(address(tokenA), swapAmt, expectedOut);

        assertEq(out, expectedOut);
        assertEq(tokenB.balanceOf(bob), expectedOut);
    }

    //  6. swap — tokenB → tokenA

    function test_swap_bToA() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);

        uint256 swapAmt = 1_000 ether;
        _mintAndApprove(bob, 0, swapAmt);

        uint256 expectedOut = amm.getAmountOut(swapAmt, LIQ_B, LIQ_A);

        vm.prank(bob);
        uint256 out = amm.swap(address(tokenB), swapAmt, expectedOut);

        assertEq(out, expectedOut);
        assertEq(tokenA.balanceOf(bob), expectedOut);
    }

    //  7. Invariant k — increases (or stays) after swap due to fee

    function test_swap_kIncreasesAfterFee() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        uint256 kBefore = amm.reserveA() * amm.reserveB();

        uint256 swapAmt = 10_000 ether;
        _mintAndApprove(bob, swapAmt, 0);
        vm.prank(bob);
        amm.swap(address(tokenA), swapAmt, 0);

        uint256 kAfter = amm.reserveA() * amm.reserveB();
        assertGe(kAfter, kBefore, "k must not decrease after swap");
    }

    //  8. Slippage protection — swap reverts below minAmountOut

    function test_swap_revertsOnSlippage() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);

        uint256 swapAmt    = 1_000 ether;
        uint256 expected   = amm.getAmountOut(swapAmt, LIQ_A, LIQ_B);
        uint256 tooHighMin = expected + 1;

        _mintAndApprove(bob, swapAmt, 0);
        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(AMM.SlippageExceeded.selector, expected, tooHighMin)
        );
        amm.swap(address(tokenA), swapAmt, tooHighMin);
    }

    //  9. removeLiquidity — reverts on slippage

    function test_removeLiquidity_revertsOnSlippage() public {
        uint256 lpMinted = _addLiquidity(alice, LIQ_A, LIQ_B);
        uint256 expectedA = (lpMinted * amm.reserveA()) / lp.totalSupply();

        vm.startPrank(alice);
        lp.approve(address(amm), lpMinted);
        vm.expectRevert(
            abi.encodeWithSelector(AMM.SlippageExceeded.selector, expectedA, expectedA + 1)
        );
        amm.removeLiquidity(lpMinted, expectedA + 1, 0);
        vm.stopPrank();
    }

    //  10. Edge case — zero amount swap reverts

    function test_swap_revertsOnZeroAmount() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        vm.prank(bob);
        vm.expectRevert(AMM.ZeroAmount.selector);
        amm.swap(address(tokenA), 0, 0);
    }

    //  11. Edge case — invalid token reverts

    function test_swap_revertsOnInvalidToken() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        vm.expectRevert(AMM.InvalidToken.selector);
        amm.swap(address(0xdead), 1 ether, 0);
    }

    //  12. Edge case — large swap causes high price impact but k holds

    function test_swap_largeSwapPriceImpact() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        uint256 kBefore = amm.reserveA() * amm.reserveB();

        uint256 bigSwap = LIQ_A / 2;
        _mintAndApprove(bob, bigSwap, 0);
        vm.prank(bob);
        uint256 out = amm.swap(address(tokenA), bigSwap, 0);

        assertLt(out, bigSwap);

        uint256 kAfter = amm.reserveA() * amm.reserveB();
        assertGe(kAfter, kBefore);
    }

    //  13. Edge case — swap with no liquidity reverts

    function test_swap_revertsWithNoLiquidity() public {
        _mintAndApprove(bob, 1 ether, 0);
        vm.prank(bob);
        vm.expectRevert(AMM.InsufficientLiquidity.selector);
        amm.swap(address(tokenA), 1 ether, 0);
    }

    //  14. getAmountOut — pure math correctness

    function test_getAmountOut_correctFormula() public view {
        uint256 amtIn      = 1_000 ether;
        uint256 resIn      = 100_000 ether;
        uint256 resOut     = 100_000 ether;

        uint256 numerator  = amtIn * 997 * resOut;
        uint256 denominator = resIn * 1000 + amtIn * 997;
        uint256 expected   = numerator / denominator;

        assertEq(amm.getAmountOut(amtIn, resIn, resOut), expected);
    }

    //  15. Multiple swaps — cumulative k growth

    function test_multipleSwaps_kGrowsMonotonically() public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        uint256 kPrev = amm.reserveA() * amm.reserveB();

        for (uint256 i = 0; i < 5; i++) {
            _mintAndApprove(bob, 1_000 ether, 1_000 ether);
            vm.startPrank(bob);
            amm.swap(address(tokenA), 1_000 ether, 0);
            amm.swap(address(tokenB), 1_000 ether, 0);
            vm.stopPrank();

            uint256 kNow = amm.reserveA() * amm.reserveB();
            assertGe(kNow, kPrev, "k must not decrease");
            kPrev = kNow;
        }
    }

    //  Fuzz — swap amount

    function testFuzz_swap_kNeverDecreases(uint256 swapAmt) public {
        _addLiquidity(alice, LIQ_A, LIQ_B);

        swapAmt = bound(swapAmt, 1, LIQ_A / 10);

        uint256 amountOut = amm.getAmountOut(swapAmt, LIQ_A, LIQ_B);
        vm.assume(amountOut > 0);

        uint256 kBefore = amm.reserveA() * amm.reserveB();

        _mintAndApprove(bob, swapAmt, 0);

        vm.prank(bob);
        amm.swap(address(tokenA), swapAmt, 0);

        assertGe(
            amm.reserveA() * amm.reserveB(),
            kBefore,
            "k must not decrease after swap"
    );
}

    function testFuzz_swap_outputNeverExceedsReserve(uint256 swapAmt) public {
        _addLiquidity(alice, LIQ_A, LIQ_B);
        swapAmt = bound(swapAmt, 1, LIQ_A / 10);

        uint256 out = amm.getAmountOut(swapAmt, amm.reserveA(), amm.reserveB());
        assertLt(out, amm.reserveB(), "output must be < reserveB");
    }
}
