// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title RiskOracle — on-chain publisher of AI risk signals
/// @notice Lives on the origin chain (Ethereum Sepolia). The off-chain AI
/// anomaly scorer (ai/) computes a risk score from price data and publishes
/// it here. The reactive contract on Reactive Lasna subscribes to the
/// `RiskSignal` event emitted by this contract.
contract RiskOracle {
    address public owner;
    address public publisher;

    uint256 public latestScore;
    bool public latestDanger;
    uint256 public latestTimestamp;
    uint256 public publishCount;

    event RiskSignal(uint256 score, bool danger, uint256 timestamp);
    event PublisherChanged(address indexed oldPublisher, address indexed newPublisher);

    error NotOwner();
    error NotPublisher();
    error ScoreOutOfRange();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
        publisher = msg.sender;
    }

    /// @notice Change who may publish risk signals (owner only).
    function setPublisher(address publisher_) external onlyOwner {
        address old = publisher;
        publisher = publisher_;
        emit PublisherChanged(old, publisher_);
    }

    /// @notice Publish a new AI risk score. Emits the event Reactive watches.
    /// @param score_ Risk score 0-100 (0 = calm, 100 = extreme stress).
    /// @param danger_ True when the model flags a dangerous regime.
    function publishRisk(uint256 score_, bool danger_) external {
        if (msg.sender != publisher) revert NotPublisher();
        if (score_ > 100) revert ScoreOutOfRange();
        latestScore = score_;
        latestDanger = danger_;
        latestTimestamp = block.timestamp;
        publishCount += 1;
        emit RiskSignal(score_, danger_, block.timestamp);
    }
}
