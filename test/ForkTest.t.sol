// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

// Minimal interfaces for mainnet contracts

interface IERC20 {
    function totalSupply()                          external view returns (uint256);
    function balanceOf(address)                     external view returns (uint256);
    function approve(address spender, uint256 amt)  external returns (bool);
    function transfer(address to, uint256 amt)      external returns (bool);
    function decimals()                             external view returns (uint8);
    function symbol()                               external view returns (string memory);
}

interface IUniswapV2Router02 {
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);

    function getAmountsOut(uint256 amountIn, address[] calldata path)
        external
        view
        returns (uint256[] memory amounts);

    function WETH() external pure returns (address);
}

interface IUniswapV2Factory {
    function getPair(address tokenA, address tokenB) external view returns (address);
}

// Fork test contract

/**
 * @title ForkTest
 * @notice Demonstrates fork testing with Foundry:
 *         - reads USDC total supply from the real mainnet contract
 *         - simulates a DAI → USDC swap via the real Uniswap V2 Router
 *
 * Run with:
 *   forge test --match-contract ForkTest --fork-url $ETH_RPC_URL -vvv
 *
 * Or configure a named fork in foundry.toml:
 *   [rpc_endpoints]
 *   mainnet = "${ETH_RPC_URL}"
 * then use vm.createSelectFork("mainnet").
 */
contract ForkTest is Test {
    address constant USDC_ADDRESS    = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant DAI_ADDRESS     = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address constant WETH_ADDRESS    = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant UNI_V2_ROUTER   = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant UNI_V2_FACTORY  = 0x5C69bEe701ef814a2B6a3EDD4B1652CB9cc5aA6f;

    // A whale address with plenty of DAI (Maker's DAI join contract)
    address constant DAI_WHALE       = 0x40ec5B33f54e0E8A33A975908C5BA1c14e5BbbDf;

    IERC20              usdc;
    IERC20              dai;
    IUniswapV2Router02  router;

    uint256 forkId;

    // setUp
    function setUp() public {
        string memory rpcUrl = vm.envOr("ETH_RPC_URL", string("https://ethereum.publicnode.com"));
        forkId = vm.createSelectFork(rpcUrl);

        usdc   = IERC20(USDC_ADDRESS);
        dai    = IERC20(DAI_ADDRESS);
        router = IUniswapV2Router02(UNI_V2_ROUTER);
    }

    //  Test 1 - Read USDC total supply from the real mainnet contract

    function test_fork_usdcTotalSupply() public view {
        uint256 supply = usdc.totalSupply();

        assertGt(supply, 1_000_000_000 * 10 ** 6, "USDC supply should be > 1B");

        console.log("USDC symbol  :", usdc.symbol());
        console.log("USDC decimals:", usdc.decimals());
        console.log("USDC total supply (raw):", supply);
        console.log(
            "USDC total supply (human):",
            supply / (10 ** usdc.decimals()),
            "USDC"
        );
    }

    /// @notice Also check USDC/DAI pair exists in UniV2 factory
    function test_fork_usdcDaiPairExists() public view {
        address pair = IUniswapV2Factory(UNI_V2_FACTORY).getPair(
            USDC_ADDRESS,
            DAI_ADDRESS
        );
        assertTrue(pair != address(0), "USDC/DAI pair must exist");
        console.log("USDC/DAI pair:", pair);
    }

    //  Test 2 - Simulate a DAI → USDC swap via the real Uniswap V2 Router

    function test_fork_uniswapV2_daiToUsdcSwap() public {
        uint256 amountIn = 1_000 ether; // 1 000 DAI (18 decimals)

        // Get expected output from the router quote
        address[] memory path = new address[](2);
        path[0] = DAI_ADDRESS;
        path[1] = USDC_ADDRESS;

        uint256[] memory amountsOut = router.getAmountsOut(amountIn, path);
        uint256 expectedOut = amountsOut[1];
        console.log("Expected USDC out (raw):", expectedOut);
        console.log(
            "Expected USDC out (human):",
            expectedOut / (10 ** usdc.decimals())
        );

        assertApproxEqRel(expectedOut, 1_000 * 10 ** 6, 0.01e18);

        vm.startPrank(DAI_WHALE);

        dai.approve(UNI_V2_ROUTER, amountIn);

        uint256 usdcBefore = usdc.balanceOf(DAI_WHALE);

        // Execute the swap (1% slippage tolerance)
        router.swapExactTokensForTokens(
            amountIn,
            (expectedOut * 99) / 100,
            path,
            DAI_WHALE,
            block.timestamp + 60
        );

        uint256 usdcAfter = usdc.balanceOf(DAI_WHALE);
        vm.stopPrank();

        uint256 received = usdcAfter - usdcBefore;
        console.log("Actual USDC received (raw):", received);

        // We received at least the min we specified
        assertGe(received, (expectedOut * 99) / 100, "Received less than minAmountOut");
    }
}
