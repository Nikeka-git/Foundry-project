// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title LPToken
 * @notice ERC-20 LP token minted/burned by the AMM contract.
 *         Only the AMM (owner) may mint or burn.
 */
contract LPToken {
    string  public constant name     = "AMM LP Token";
    string  public constant symbol   = "ALP";
    uint8   public constant decimals = 18;

    uint256 public totalSupply;
    address public amm;          

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner_, address indexed spender, uint256 value);

    error OnlyAMM();
    error ZeroAddress();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(address _amm) {
        amm = _amm;
    }

    modifier onlyAMM() {
        if (msg.sender != amm) revert OnlyAMM();
        _;
    }

    // AMM-only

    function mint(address to, uint256 amount) external onlyAMM {
        if (to == address(0)) revert ZeroAddress();
        totalSupply   += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function burn(address from, uint256 amount) external onlyAMM {
        if (balanceOf[from] < amount) revert InsufficientBalance();
        balanceOf[from] -= amount;
        totalSupply     -= amount;
        emit Transfer(from, address(0), amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (to == address(0)) revert ZeroAddress();
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        balanceOf[msg.sender] -= amount;
        balanceOf[to]         += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (allowance[from][msg.sender] < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        allowance[from][msg.sender] -= amount;
        balanceOf[from]             -= amount;
        balanceOf[to]               += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}
