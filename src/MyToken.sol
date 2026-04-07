// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title MyToken
 * @notice Simple ERC-20 token for Task 1 of Assignment 2
 */
contract MyToken {
    // State
    string  public name;
    string  public symbol;
    uint8   public decimals;
    uint256 public totalSupply;
    address public owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    // Events
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);

    // Errors
    error InsufficientBalance(uint256 have, uint256 want);
    error InsufficientAllowance(uint256 have, uint256 want);
    error ZeroAddress();
    error ZeroAmount();
    error OnlyOwner();
    error Overflow();

    // Constructor
    constructor(string memory _name, string memory _symbol, uint8 _decimals) {
        name     = _name;
        symbol   = _symbol;
        decimals = _decimals;
        owner    = msg.sender;
    }

    // Modifiers
    modifier onlyOwner() {
        if (msg.sender != owner) revert OnlyOwner();
        _;
    }

    // External 

    /// @notice Mint new tokens; only the owner can call this.
    function mint(address to, uint256 amount) external onlyOwner {
        if (to == address(0))  revert ZeroAddress();
        if (amount == 0)       revert ZeroAmount();
        // overflow guard
        if (totalSupply + amount < totalSupply) revert Overflow();

        totalSupply     += amount;
        balanceOf[to]   += amount;
        emit Mint(to, amount);
        emit Transfer(address(0), to, amount);
    }

    /// @notice Burn tokens from caller's balance.
    function burn(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        if (balanceOf[msg.sender] < amount)
            revert InsufficientBalance(balanceOf[msg.sender], amount);

        balanceOf[msg.sender] -= amount;
        totalSupply           -= amount;
        emit Burn(msg.sender, amount);
        emit Transfer(msg.sender, address(0), amount);
    }

    /// @notice Transfer tokens to `to`.
    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    /// @notice Approve `spender` to spend `amount` on behalf of caller.
    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /// @notice Transfer tokens from `from` to `to` using allowance.
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount)
            revert InsufficientAllowance(allowed, amount);

        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    // Internal 

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0))   revert ZeroAddress();
        if (amount == 0)        revert ZeroAmount();
        if (balanceOf[from] < amount)
            revert InsufficientBalance(balanceOf[from], amount);

        balanceOf[from] -= amount;
        balanceOf[to]   += amount;
        emit Transfer(from, to, amount);
    }
}
