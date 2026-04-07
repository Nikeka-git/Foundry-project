// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/MyToken.sol";
import "../src/AMM.sol";

/**
 * @notice Deployment script for Assignment 2.
 *
 * Usage (local Anvil):
 *   anvil &
 *   forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 \
 *         --private-key $PRIVATE_KEY --broadcast -vvv
 *
 * Usage (Sepolia testnet):
 *   forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL \
 *         --private-key $PRIVATE_KEY --broadcast --verify -vvv
 */
contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);

        MyToken tokenA = new MyToken("Alpha Token", "ALPHA", 18);
        MyToken tokenB = new MyToken("Beta Token",  "BETA",  18);

        uint256 supply = 10_000_000 ether;
        tokenA.mint(deployer, supply);
        tokenB.mint(deployer, supply);

        // Deploy AMM
        AMM amm = new AMM(address(tokenA), address(tokenB));

        // Seed initial liquidity
        uint256 seedA = 1_000_000 ether;
        uint256 seedB = 1_000_000 ether;
        tokenA.approve(address(amm), seedA);
        tokenB.approve(address(amm), seedB);
        amm.addLiquidity(seedA, seedB, 0, 0);

        vm.stopBroadcast();

        // Print deployment info
        console.log("=== Deployment Summary ===");
        console.log("TokenA    :", address(tokenA));
        console.log("TokenB    :", address(tokenB));
        console.log("AMM       :", address(amm));
        console.log("LP Token  :", address(amm.lpToken()));
        console.log("ReserveA  :", amm.reserveA() / 1 ether, "ALPHA");
        console.log("ReserveB  :", amm.reserveB() / 1 ether, "BETA");
    }
}
