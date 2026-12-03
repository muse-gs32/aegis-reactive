// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContractMinimal, CallbackConfiguration, LogRecord } from "./ReactiveTypes.sol";

/// @title AegisReactive — Reactive contract that turns AI risk signals into
/// cross-chain circuit-breaker callbacks
/// @notice Lives on Reactive Lasna (chain 5318007). Subscribes to the
/// `RiskSignal` event of the RiskOracle on the origin chain (Ethereum
/// Sepolia). When the AI flags danger it requests a callback that puts the
/// AegisVault on Sepolia into defensive mode; when the signal clears it
/// requests a callback that lifts the defence.
/// @dev Written against the public Reactive Omni docs only (no reactive
/// library import). The system contract address and the subscription /
/// callback ABI are public protocol facts documented at
/// https://dev.reactive.network.
contract AegisReactive {
    /// @notice Reactive Network system contract (same on mainnet and Lasna).
    ISystemContractMinimal internal constant SYSTEM =
        ISystemContractMinimal(payable(0x8888888888888888888888888888888888888888));

    /// @notice Wildcard value for topic positions we do not filter on.
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    /// @notice Gas limit requested for destination callbacks (>= 100_000 minimum).
    /// @dev Raised 2026-12-03 from 500_000 to 2_000_000: enterDefensive
    /// callbacks deterministically ran out of gas on Sepolia at the old
    /// limit (target txs burned exactly 322,728 gas and failed), while
    /// the cheaper exitDefensive always delivered.
    uint64 internal constant CALLBACK_GAS_LIMIT = 2_000_000;

    /// @notice keccak256("RiskSignal(uint256,bool,uint256)")
    uint256 public immutable riskTopic0;

    address public owner;
    uint256 public immutable originChainId;
    address public immutable originContract;
    address public vault;
    uint256 public immutable destinationChainId;

    bool public defensive;
    uint256 public lastScore;
    bool public lastDanger;
    uint256 public reactCount;
    uint256 public callbackCount;
    uint256 public lastReactBlock;

    event Reacted(uint256 indexed originTxHash, uint256 score, bool danger, string action);
    event CallbackRequested(uint256 score, bool danger, string action);
    event VaultChanged(address indexed oldVault, address indexed newVault);

    error NotOwner();
    error NotSystem();
    error VaultNotSet();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlySystem() {
        if (msg.sender != address(SYSTEM)) revert NotSystem();
        _;
    }

    /// @param originChainId_ Origin chain id (Ethereum Sepolia = 11155111).
    /// @param originContract_ RiskOracle address on the origin chain.
    /// @param vault_ AegisVault address on the destination chain (may be
    ///  address(0) at deploy time and set later via setVault).
    /// @param destinationChainId_ Destination chain id (Sepolia = 11155111).
    constructor(
        uint256 originChainId_,
        address originContract_,
        address vault_,
        uint256 destinationChainId_
    ) payable {
        owner = msg.sender;
        originChainId = originChainId_;
        originContract = originContract_;
        vault = vault_;
        destinationChainId = destinationChainId_;
        riskTopic0 = uint256(keccak256("RiskSignal(uint256,bool,uint256)"));
        SYSTEM.subscribe(
            originChainId_,
            originContract_,
            riskTopic0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Accept plain REACT transfers (manual funding path).
    receive() external payable {}

    /// @notice Set (or change) the vault that receives callbacks. Owner only.
    function setVault(address vault_) external onlyOwner {
        address old = vault;
        vault = vault_;
        emit VaultChanged(old, vault_);
    }

    /// @notice Settle outstanding debt from this contract's balance.
    /// @dev Forwards the whole balance to the system contract as reserves
    /// via depositTo, which settles debt first.
    function coverDebt() external {
        SYSTEM.depositTo{ value: address(this).balance }(address(this));
    }

    /// @notice Pay a fee charged by the system contract (called by SYSTEM
    /// when reserves are empty). Only the system contract may call it.
    function pay(uint256 amount_) external {
        if (msg.sender != address(SYSTEM)) revert NotSystem();
        if (amount_ > address(this).balance) revert("AegisReactive: insufficient balance");
        payable(msg.sender).transfer(amount_);
    }

    /// @notice Entry point called by the system contract for each matching log.
    /// @dev RiskSignal has no indexed params, so it arrives as LOG1
    /// (opCode == 1) with data = abi.encode(score, danger, timestamp).
    /// Logs that do not match fall through silently (never revert: a
    /// reverting react() is still billed).
    function react(LogRecord memory log_) external onlySystem {
        lastReactBlock = block.number;
        reactCount += 1;
        if (log_.topic0 != riskTopic0 || log_.opCode != 1) {
            return;
        }
        (uint256 score, bool danger, ) = abi.decode(log_.data, (uint256, bool, uint256));
        lastScore = score;
        lastDanger = danger;

        // A reverting react() is still billed, so never revert for a
        // configuration problem: record it and fall through.
        if (vault == address(0)) {
            emit Reacted(log_.txHash, score, danger, "vault-unset");
            return;
        }

        if (danger && !defensive) {
            defensive = true;
            emit Reacted(log_.txHash, score, danger, "enterDefensive");
            _requestEnterDefensive(score);
        } else if (!danger && defensive) {
            defensive = false;
            emit Reacted(log_.txHash, score, danger, "exitDefensive");
            _requestExitDefensive();
        } else {
            emit Reacted(log_.txHash, score, danger, "noop");
        }
    }

    function _requestEnterDefensive(uint256 score_) internal {
        if (vault == address(0)) revert VaultNotSet();
        bytes memory payload = abi.encodeWithSignature(
            "enterDefensive(address,uint256)",
            address(0), // placeholder: proxy injects this contract's address
            score_
        );
        SYSTEM.requestCallbackV_1_0(
            CallbackConfiguration({
                chainId: destinationChainId,
                recipient: vault,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
        callbackCount += 1;
        emit CallbackRequested(score_, true, "enterDefensive");
    }

    function _requestExitDefensive() internal {
        if (vault == address(0)) revert VaultNotSet();
        bytes memory payload = abi.encodeWithSignature(
            "exitDefensive(address)",
            address(0) // placeholder: proxy injects this contract's address
        );
        SYSTEM.requestCallbackV_1_0(
            CallbackConfiguration({
                chainId: destinationChainId,
                recipient: vault,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
        callbackCount += 1;
        emit CallbackRequested(0, false, "exitDefensive");
    }
}
