// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ICallbackProxyMinimal } from "./ReactiveTypes.sol";

/// @title AegisVault — destination-chain vault with a Reactive-driven circuit breaker
/// @notice Lives on the destination chain (Ethereum Sepolia). Holds mock
/// protected funds (native ETH deposits). Only the authorized reactive
/// contract, via the Reactive callback proxy, can flip the vault into or
/// out of defensive mode. While defensive, withdrawals are blocked.
/// @dev Written against the public Reactive Omni docs only (no reactive
/// library import). Both guards from the docs are enforced on every
/// callback: the caller must be the callback proxy, and the injected
/// sender address must be the authorized reactive contract.
contract AegisVault {
    ICallbackProxyMinimal public immutable callbackProxy;
    address public immutable reactiveContract;

    bool public defensive;
    uint256 public lastScore;
    uint256 public lastDefensiveAt;
    uint256 public totalDeposited;
    mapping(address => uint256) public balances;

    event Deposited(address indexed account, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event DefensiveEntered(address indexed reactive, uint256 score, uint256 timestamp);
    event DefensiveExited(address indexed reactive, uint256 timestamp);

    error NotCallbackProxy();
    error NotReactiveContract();
    error VaultDefensive();
    error InsufficientBalance();

    modifier onlyCallbackProxy() {
        if (msg.sender != address(callbackProxy)) revert NotCallbackProxy();
        _;
    }

    modifier onlyReactiveContract(address reactive_) {
        if (reactive_ != reactiveContract) revert NotReactiveContract();
        _;
    }

    /// @param callbackProxy_ Callback proxy on this chain (Sepolia:
    ///  0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4).
    /// @param reactiveContract_ AegisReactive address on Reactive Lasna.
    constructor(ICallbackProxyMinimal callbackProxy_, address reactiveContract_) payable {
        if (reactiveContract_ == address(0)) revert NotReactiveContract();
        callbackProxy = callbackProxy_;
        reactiveContract = reactiveContract_;
    }

    /// @notice Accept plain ETH transfers (manual funding path).
    receive() external payable {}

    /// @notice Settle outstanding debt from this contract's balance.
    function coverDebt() external {
        callbackProxy.depositTo{ value: address(this).balance }(address(this));
    }

    /// @notice Pay a fee charged by the callback proxy (called by the proxy
    /// when reserves are empty). Only the proxy may call it.
    function pay(uint256 amount_) external {
        if (msg.sender != address(callbackProxy)) revert NotCallbackProxy();
        if (amount_ > address(this).balance) revert("AegisVault: insufficient balance");
        payable(msg.sender).transfer(amount_);
    }

    /// @notice Callback: enter defensive mode. Called by the proxy on behalf
    /// of the reactive contract. The proxy overwrites the first payload
    /// argument with the reactive contract's address.
    function enterDefensive(address reactive_, uint256 score_)
        external
        onlyCallbackProxy
        onlyReactiveContract(reactive_)
    {
        defensive = true;
        lastScore = score_;
        lastDefensiveAt = block.timestamp;
        emit DefensiveEntered(reactive_, score_, block.timestamp);
    }

    /// @notice Callback: leave defensive mode. Same double guard.
    function exitDefensive(address reactive_)
        external
        onlyCallbackProxy
        onlyReactiveContract(reactive_)
    {
        defensive = false;
        emit DefensiveExited(reactive_, block.timestamp);
    }

    /// @notice Deposit native ETH as mock protected funds.
    function deposit() external payable {
        balances[msg.sender] += msg.value;
        totalDeposited += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Withdraw deposited funds. Blocked while defensive.
    function withdraw(uint256 amount_) external {
        if (defensive) revert VaultDefensive();
        if (balances[msg.sender] < amount_) revert InsufficientBalance();
        balances[msg.sender] -= amount_;
        totalDeposited -= amount_;
        emit Withdrawn(msg.sender, amount_);
        payable(msg.sender).transfer(amount_);
    }
}
