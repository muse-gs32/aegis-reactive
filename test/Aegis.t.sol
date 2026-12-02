// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { RiskOracle } from "../src/RiskOracle.sol";
import { AegisReactive } from "../src/AegisReactive.sol";
import { AegisVault } from "../src/AegisVault.sol";
import { ISystemContractMinimal, ICallbackProxyMinimal, LogRecord } from "../src/ReactiveTypes.sol";
import { MockSystem } from "./mocks/Mocks.sol";
import { MockProxy } from "./mocks/MockProxy.sol";
import { CallbackConfiguration } from "../src/ReactiveTypes.sol";

contract AegisTest is Test {
    address internal constant SYSTEM_ADDR = 0x8888888888888888888888888888888888888888;
    uint256 internal constant SEPOLIA = 11155111;

    RiskOracle internal oracle;
    AegisReactive internal reactive;
    AegisVault internal vault;
    MockProxy internal proxy;
    ISystemContractMinimal internal system;
    MockSystem internal sys;

    uint256 internal riskTopic;

    function setUp() public {
        // Etch the mock system contract at the real system address.
        MockSystem mock = new MockSystem();
        vm.etch(SYSTEM_ADDR, address(mock).code);
        system = ISystemContractMinimal(SYSTEM_ADDR);
        sys = MockSystem(SYSTEM_ADDR);
        vm.deal(address(this), 100 ether);

        oracle = new RiskOracle();
        proxy = new MockProxy();
        riskTopic = uint256(keccak256("RiskSignal(uint256,bool,uint256)"));

        // Deploy the reactive contract first (it subscribes in the constructor).
        reactive = new AegisReactive(SEPOLIA, address(oracle), address(0), SEPOLIA);
        // Then the vault, wired to the reactive contract.
        vault = new AegisVault(ICallbackProxyMinimal(address(proxy)), address(reactive));
        // Then set the vault on the reactive contract.
        reactive.setVault(address(vault));
    }

    function _riskLog(uint256 score_, bool danger_) internal view returns (LogRecord memory) {
        return LogRecord({
            chainId: SEPOLIA,
            contractAddress: address(oracle),
            topic0: riskTopic,
            topic1: 0,
            topic2: 0,
            topic3: 0,
            data: abi.encode(score_, danger_, uint256(1_700_000_000)),
            blockNumber: block.number,
            opCode: 1,
            blockHash: uint256(bytes32(uint256(0x1234))),
            txHash: uint256(keccak256("origin-tx")),
            logIndex: 0
        });
    }

    function _deliverReact(LogRecord memory log_) internal {
        vm.prank(SYSTEM_ADDR);
        reactive.react(log_);
    }

    // --- RiskOracle ---

    function test_oraclePublishesAndStoresLatest() public {
        vm.expectEmit(false, false, false, true);
        emit RiskOracle.RiskSignal(42, false, block.timestamp);
        oracle.publishRisk(42, false);
        assertEq(oracle.latestScore(), 42);
        assertEq(oracle.latestDanger(), false);
        assertEq(oracle.publishCount(), 1);
    }

    function test_oracleRejectsNonPublisher() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert(RiskOracle.NotPublisher.selector);
        oracle.publishRisk(10, false);
    }

    function test_oracleRejectsScoreOver100() public {
        vm.expectRevert(RiskOracle.ScoreOutOfRange.selector);
        oracle.publishRisk(101, true);
    }

    // --- Subscription ---

    function test_reactiveSubscribesOnDeploy() public view {
        assertEq(sys.subscriptionCount(), 1);
        (uint256 chainId, address contractAddr, uint256 topic0) = sys.subscriptions(0);
        assertEq(chainId, SEPOLIA);
        assertEq(contractAddr, address(oracle));
        assertEq(topic0, riskTopic);
        assertEq(reactive.riskTopic0(), riskTopic);
    }

    // --- react(): danger -> callback -> vault defensive ---

    function test_dangerSignalRequestsEnterDefensiveCallback() public {
        _deliverReact(_riskLog(85, true));
        assertEq(reactive.lastScore(), 85);
        assertTrue(reactive.lastDanger());
        assertTrue(reactive.defensive());
        assertEq(reactive.reactCount(), 1);
        assertEq(reactive.callbackCount(), 1);
        assertEq(sys.callbackCount(), 1);
        CallbackConfiguration memory cb = sys.lastCallback();
        assertEq(cb.chainId, SEPOLIA);
        assertEq(cb.recipient, address(vault));
        assertGe(cb.gasLimit, 100_000);
        // Payload must call enterDefensive(address,uint256) with a zero
        // placeholder first arg (the proxy injects the reactive address).
        bytes4 selector = bytes4(cb.payload);
        assertEq(selector, bytes4(keccak256("enterDefensive(address,uint256)")));
        (address arg0, uint256 argScore) = abi.decode(
            _stripSelector(cb.payload),
            (address, uint256)
        );
        assertEq(arg0, address(0));
        assertEq(argScore, 85);
    }

    function test_duplicateDangerDoesNotReRequest() public {
        _deliverReact(_riskLog(85, true));
        _deliverReact(_riskLog(90, true));
        assertEq(reactive.callbackCount(), 1);
        assertEq(reactive.lastScore(), 90);
    }

    function test_allClearRequestsExitDefensiveCallback() public {
        _deliverReact(_riskLog(85, true));
        _deliverReact(_riskLog(20, false));
        assertFalse(reactive.defensive());
        assertEq(reactive.callbackCount(), 2);
        CallbackConfiguration memory cb = sys.lastCallback();
        assertEq(bytes4(cb.payload), bytes4(keccak256("exitDefensive(address)")));
    }

    function test_calmSignalWhileCalmIsNoop() public {
        _deliverReact(_riskLog(20, false));
        assertEq(reactive.callbackCount(), 0);
        assertFalse(reactive.defensive());
    }

    function test_unrelatedLogFallsThrough() public {
        LogRecord memory log = _riskLog(85, true);
        log.topic0 = uint256(keccak256("Transfer(address,address,uint256)"));
        _deliverReact(log);
        assertEq(reactive.callbackCount(), 0);
        assertEq(reactive.reactCount(), 1);
    }

    function test_reactRejectsNonSystemCaller() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert(AegisReactive.NotSystem.selector);
        reactive.react(_riskLog(85, true));
    }

    // --- Vault: callback guards + circuit breaker ---

    function test_vaultEntersDefensiveViaProxy() public {
        proxy.deliverEnter(address(vault), address(reactive), 85);
        assertTrue(vault.defensive());
        assertEq(vault.lastScore(), 85);
    }

    function test_vaultRejectsDirectCallbackCall() public {
        vm.expectRevert(AegisVault.NotCallbackProxy.selector);
        vault.enterDefensive(address(reactive), 85);
    }

    function test_vaultRejectsWrongReactiveSender() public {
        vm.expectRevert(AegisVault.NotReactiveContract.selector);
        proxy.deliverEnter(address(vault), address(0xBEEF), 85);
    }

    function test_vaultBlocksWithdrawWhileDefensive() public {
        vault.deposit{ value: 1 ether }();
        proxy.deliverEnter(address(vault), address(reactive), 85);
        vm.expectRevert(AegisVault.VaultDefensive.selector);
        vault.withdraw(0.5 ether);
        proxy.deliverExit(address(vault), address(reactive));
        assertFalse(vault.defensive());
        vault.withdraw(0.5 ether);
        assertEq(vault.balances(address(this)), 0.5 ether);
    }

    function test_vaultDepositWithdrawHappyPath() public {
        vault.deposit{ value: 2 ether }();
        assertEq(vault.balances(address(this)), 2 ether);
        vault.withdraw(2 ether);
        assertEq(vault.balances(address(this)), 0);
    }

    // --- Full loop: publish -> react -> callback -> vault ---

    function test_fullLoopEndToEnd() public {
        vault.deposit{ value: 1 ether }();
        oracle.publishRisk(88, true);
        _deliverReact(_riskLog(88, true));
        CallbackConfiguration memory cb = sys.lastCallback();
        // Simulate the proxy delivering the recorded callback.
        (address arg0, uint256 argScore) = abi.decode(_stripSelector(cb.payload), (address, uint256));
        assertEq(arg0, address(0)); // placeholder, proxy injects reactive address
        proxy.deliverEnter(cb.recipient, address(reactive), argScore);
        assertTrue(vault.defensive());
        vm.expectRevert(AegisVault.VaultDefensive.selector);
        vault.withdraw(0.1 ether);

        oracle.publishRisk(15, false);
        _deliverReact(_riskLog(15, false));
        CallbackConfiguration memory cb2 = sys.lastCallback();
        assertEq(bytes4(cb2.payload), bytes4(keccak256("exitDefensive(address)")));
        proxy.deliverExit(cb2.recipient, address(reactive));
        assertFalse(vault.defensive());
        vault.withdraw(1 ether);
    }

    function _stripSelector(bytes memory payload_) internal pure returns (bytes memory) {
        bytes memory out = new bytes(payload_.length - 4);
        for (uint256 i = 0; i < out.length; i++) {
            out[i] = payload_[i + 4];
        }
        return out;
    }

    receive() external payable {}
}
