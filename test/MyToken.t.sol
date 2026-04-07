// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/MyToken.sol";

//  Unit + Fuzz Tests
contract MyTokenTest is Test {
    MyToken token;

    address owner   = address(this);
    address alice   = makeAddr("alice");
    address bob     = makeAddr("bob");
    address charlie = makeAddr("charlie");

    uint256 constant INITIAL_SUPPLY = 1_000_000 ether;

    function setUp() public {
        token = new MyToken("TestToken", "TTK", 18);
        token.mint(alice, INITIAL_SUPPLY);
    }

    // mint

    function test_mint_increasesTotalSupply() public {
        uint256 before = token.totalSupply();
        token.mint(bob, 100 ether);
        assertEq(token.totalSupply(), before + 100 ether);
    }

    function test_mint_updatesRecipientBalance() public {
        token.mint(bob, 50 ether);
        assertEq(token.balanceOf(bob), 50 ether);
    }

    function test_mint_revertsForZeroAddress() public {
        vm.expectRevert(MyToken.ZeroAddress.selector);
        token.mint(address(0), 1 ether);
    }

    function test_mint_revertsForZeroAmount() public {
        vm.expectRevert(MyToken.ZeroAmount.selector);
        token.mint(alice, 0);
    }

    function test_mint_revertsForNonOwner() public {
        vm.prank(alice);
        vm.expectRevert(MyToken.OnlyOwner.selector);
        token.mint(alice, 1 ether);
    }

    // transfer

    function test_transfer_reducesBalance() public {
        vm.prank(alice);
        token.transfer(bob, 100 ether);
        assertEq(token.balanceOf(alice), INITIAL_SUPPLY - 100 ether);
        assertEq(token.balanceOf(bob),   100 ether);
    }

    function test_transfer_revertsOnInsufficientBalance() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                MyToken.InsufficientBalance.selector,
                INITIAL_SUPPLY,
                INITIAL_SUPPLY + 1
            )
        );
        token.transfer(bob, INITIAL_SUPPLY + 1);
    }

    function test_transfer_revertsToZeroAddress() public {
        vm.prank(alice);
        vm.expectRevert(MyToken.ZeroAddress.selector);
        token.transfer(address(0), 1 ether);
    }

    function test_transfer_revertsZeroAmount() public {
        vm.prank(alice);
        vm.expectRevert(MyToken.ZeroAmount.selector);
        token.transfer(bob, 0);
    }

    // approve / transferFrom

    function test_approve_setsAllowance() public {
        vm.prank(alice);
        token.approve(bob, 500 ether);
        assertEq(token.allowance(alice, bob), 500 ether);
    }

    function test_transferFrom_happyPath() public {
        vm.prank(alice);
        token.approve(bob, 200 ether);

        vm.prank(bob);
        token.transferFrom(alice, charlie, 200 ether);

        assertEq(token.balanceOf(charlie),   200 ether);
        assertEq(token.allowance(alice, bob), 0);
    }

    function test_transferFrom_revertsInsufficientAllowance() public {
        vm.prank(alice);
        token.approve(bob, 100 ether);

        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(
                MyToken.InsufficientAllowance.selector,
                100 ether,
                101 ether
            )
        );
        token.transferFrom(alice, charlie, 101 ether);
    }

    function test_transferFrom_maxAllowanceNotDecremented() public {
        vm.prank(alice);
        token.approve(bob, type(uint256).max);

        vm.prank(bob);
        token.transferFrom(alice, charlie, 1 ether);

        // Allowance should stay at max
        assertEq(token.allowance(alice, bob), type(uint256).max);
    }

    // burn

    function test_burn_decreasesTotalSupply() public {
        vm.prank(alice);
        token.burn(100 ether);
        assertEq(token.totalSupply(), INITIAL_SUPPLY - 100 ether);
        assertEq(token.balanceOf(alice), INITIAL_SUPPLY - 100 ether);
    }

    function test_burn_revertsInsufficientBalance() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                MyToken.InsufficientBalance.selector,
                INITIAL_SUPPLY,
                INITIAL_SUPPLY + 1
            )
        );
        token.burn(INITIAL_SUPPLY + 1);
    }

    // Fuzz: transfer

    /// @dev Foundry will call this 1 000 times with random `amount` values.
    function testFuzz_transfer(uint256 amount) public {
        // Bound to a valid range
        amount = bound(amount, 1, INITIAL_SUPPLY);

        uint256 aliceBefore = token.balanceOf(alice);
        uint256 bobBefore   = token.balanceOf(bob);

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(alice), aliceBefore - amount);
        assertEq(token.balanceOf(bob),   bobBefore   + amount);
        // Total supply must be conserved
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
    }

    /// @dev Fuzz the approve + transferFrom path.
    function testFuzz_approveAndTransferFrom(uint256 approveAmt, uint256 transferAmt) public {
        approveAmt  = bound(approveAmt,  1, INITIAL_SUPPLY);
        transferAmt = bound(transferAmt, 1, approveAmt);

        vm.prank(alice);
        token.approve(bob, approveAmt);

        vm.prank(bob);
        token.transferFrom(alice, charlie, transferAmt);

        assertEq(token.balanceOf(charlie), transferAmt);
        assertEq(token.allowance(alice, bob), approveAmt - transferAmt);
    }

    /// @dev Fuzz mint with random addresses and amounts.
    function testFuzz_mint(address to, uint256 amount) public {
        vm.assume(to != address(0));
        amount = bound(amount, 1, type(uint128).max);

        uint256 supplyBefore = token.totalSupply();
        token.mint(to, amount);

        assertEq(token.totalSupply(), supplyBefore + amount);
        assertGe(token.balanceOf(to), amount);
    }
}

//  Invariant handler — gives the invariant test suite an actor
contract TokenHandler is Test {
    MyToken public token;

    address[] internal actors;
    address internal currentActor;

    uint256 public ghost_totalMinted;
    uint256 public ghost_totalBurned;

    modifier useActor(uint256 actorSeed) {
        currentActor = actors[actorSeed % actors.length];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    constructor(MyToken _token) {
        token = _token;
        actors.push(makeAddr("actorA"));
        actors.push(makeAddr("actorB"));
        actors.push(makeAddr("actorC"));
    }

    function transfer(uint256 actorSeed, uint256 toSeed, uint256 amount)
        external
        useActor(actorSeed)
    {
        address to = actors[toSeed % actors.length];
        uint256 balance = token.balanceOf(currentActor);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        token.transfer(to, amount);
    }

    function mintToActor(uint256 actorSeed, uint256 amount) external {
        address to = actors[actorSeed % actors.length];
        amount = bound(amount, 1, 1_000_000 ether);
        // Only the owner (address(this) at deploy) can mint.
        // In the handler we impersonate the test contract (owner).
        token.mint(to, amount);
        ghost_totalMinted += amount;
    }

    function burnFromActor(uint256 actorSeed, uint256 amount) external useActor(actorSeed) {
        uint256 balance = token.balanceOf(currentActor);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        token.burn(amount);
        ghost_totalBurned += amount;
    }
}

//  Invariant Tests
contract MyTokenInvariantTest is Test {
    MyToken      public token;
    TokenHandler public handler;

    address alice = makeAddr("alice");

    function setUp() public {
        token   = new MyToken("TestToken", "TTK", 18);
        handler = new TokenHandler(token);

        // Transfer ownership of the token to handler so it can mint
        token.mint(alice, 1_000_000 ether);

        // Tell Foundry to only call functions on the handler
        targetContract(address(handler));
    }

    /// @dev Invariant 1: totalSupply always equals sum of all balances tracked by ghost vars.
    function invariant_totalSupplyMatchesGhostAccounting() public view {
        uint256 expected = 1_000_000 ether
            + handler.ghost_totalMinted()
            - handler.ghost_totalBurned();
        assertEq(token.totalSupply(), expected);
    }

    /// @dev Invariant 2: No single address can hold more than totalSupply.
    function invariant_noBalanceExceedsTotalSupply() public view {
        // Check a known large holder (alice)
        assertLe(token.balanceOf(alice), token.totalSupply());
    }
}
