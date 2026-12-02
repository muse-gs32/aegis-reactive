// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { AegisVault } from "../../src/AegisVault.sol";

/// @notice Test double for a Reactive callback proxy.
/// `deliver*` calls the vault the way the real proxy would: msg.sender is
/// this contract, and the first payload argument is the reactive address.
/// Calls go through the vault interface so reverts propagate with their
/// original reason.
contract MockProxy {
    function deliverEnter(address vault_, address reactive_, uint256 score_) external {
        AegisVault(payable(vault_)).enterDefensive(reactive_, score_);
    }

    function deliverExit(address vault_, address reactive_) external {
        AegisVault(payable(vault_)).exitDefensive(reactive_);
    }
}
