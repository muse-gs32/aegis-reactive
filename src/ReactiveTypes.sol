// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title Minimal Reactive Network interfaces (hand-written from the public docs)
/// @notice These are minimal hand-written interfaces for the Reactive Network
/// system contract, derived from the public documentation at
/// https://dev.reactive.network (Reactive Contracts, Callback Contracts,
/// Economy). No third-party reactive library is imported: the protocol is
/// defined by the system contract ABI, which is public and documented.
/// @dev Verified against docs:
///  - SYSTEM address 0x8888888888888888888888888888888888888888 (mainnet + Lasna)
///  - subscribe(uint256,address,uint256,uint256,uint256,uint256)
///  - requestCallbackV_1_0(CallbackConfiguration_V_1_0)
///  - LogRecord field order: chainId, contractAddress, topic0-3, data,
///    blockNumber, opCode, blockHash, txHash, logIndex
///  - REACTIVE_IGNORE wildcard topic value

/// @notice Normalized EVM log delivered to `react()`.
struct LogRecord {
    uint256 chainId;
    address contractAddress;
    uint256 topic0;
    uint256 topic1;
    uint256 topic2;
    uint256 topic3;
    bytes data;
    uint256 blockNumber;
    uint256 opCode;
    uint256 blockHash;
    uint256 txHash;
    uint256 logIndex;
}

/// @notice Callback configuration (V_1_0) for the system contract.
struct CallbackConfiguration {
    uint256 chainId;
    address recipient;
    uint64 gasLimit;
    bytes payload;
}

/// @notice Minimal view of the Reactive Network system contract.
interface ISystemContractMinimal {
    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external;

    function unsubscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external;

    function requestCallbackV_1_0(CallbackConfiguration memory config_) external;

    function depositTo(address recipient_) external payable;

    function debt(address account_) external view returns (uint256);

    function reserves(address account_) external view returns (uint256);
}

/// @notice Minimal view of a Reactive callback proxy (destination chain).
interface ICallbackProxyMinimal {
    function depositTo(address recipient_) external payable;

    function debt(address account_) external view returns (uint256);

    function reserves(address account_) external view returns (uint256);
}
