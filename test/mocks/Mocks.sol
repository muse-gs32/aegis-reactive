// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContractMinimal, CallbackConfiguration, LogRecord } from "../../src/ReactiveTypes.sol";

/// @notice Test double for the Reactive system contract.
/// In tests this contract's runtime code is etched at the real system
/// address (0x8888...) so the reactive contract under test talks to it.
contract MockSystem {
    struct Subscription {
        uint256 chainId;
        address contractAddr;
        uint256 topic0;
    }

    Subscription[] public subscriptions;
    CallbackConfiguration[] public callbackRequests;
    mapping(address => uint256) public reservesMap;
    mapping(address => uint256) public debtMap;

    event Subscribed(uint256 chainId, address contractAddr, uint256 topic0);
    event CallbackRequested(uint256 chainId, address recipient, uint64 gasLimit, bytes payload);

    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256,
        uint256,
        uint256
    ) external {
        subscriptions.push(Subscription(chainId_, contract_, topic0_));
        emit Subscribed(chainId_, contract_, topic0_);
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function requestCallbackV_1_0(CallbackConfiguration memory config_) external {
        callbackRequests.push(config_);
        emit CallbackRequested(config_.chainId, config_.recipient, config_.gasLimit, config_.payload);
    }

    function depositTo(address recipient_) external payable {
        reservesMap[recipient_] += msg.value;
    }

    function debt(address account_) external view returns (uint256) {
        return debtMap[account_];
    }

    function reserves(address account_) external view returns (uint256) {
        return reservesMap[account_];
    }

    function subscriptionCount() external view returns (uint256) {
        return subscriptions.length;
    }

    function callbackCount() external view returns (uint256) {
        return callbackRequests.length;
    }

    function lastCallback() external view returns (CallbackConfiguration memory) {
        return callbackRequests[callbackRequests.length - 1];
    }
}
