// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs.
/// Signature and revert string are copied verbatim from Node07's own
/// cited evidence for finding UPGRADEABILITY-01 (not independently
/// re-read from full VToken/VBep20Delegator source in this pass):
///
///   "function _setImplementation(...) public { require(msg.sender ==
///   admin, "VBep20Delegator::_setImplementation: Caller must be
///   admin"); ... }"
///
/// Constructor evidence in the same finding confirms the call shape:
/// _setImplementation(implementation_, false, becomeImplementationData)
/// i.e. (address, bool, bytes).
interface IVBep20DelegatorAdmin {
    function _setImplementation(
        address implementation_,
        bool allowResign,
        bytes calldata becomeImplementationData
    ) external;
}

/// @dev Interface for the ACCESS-CONTROL-01 target function. Unlike the
/// UPGRADEABILITY-01 interface above, this signature and its revert
/// string were independently re-read directly from Venus's own GitHub
/// source (VenusProtocol/venus-protocol, develop branch,
/// contracts/Tokens/VTokens/VToken.sol, fetched fresh this session --
/// not guessed and not taken solely from Node07's evidence, which only
/// quoted ensureAllowed()'s definition, not a real call site):
///
///   function _setReserveFactor(uint newReserveFactorMantissa_)
///       external override nonReentrant returns (uint)
///   {
///       ensureAllowed("_setReserveFactor(uint256)");
///       ...
///   }
///
///   function ensureAllowed(string memory functionSig) private view {
///       require(
///           IAccessControlManagerV8(accessControlManager).isAllowedToCall(msg.sender, functionSig),
///           "access denied"
///       );
///   }
///
/// The access check fires before any state change (accrueInterest()
/// and the actual factor update happen after), so this is a clean,
/// side-effect-free permission-boundary test -- a reverting call here
/// tells us only about the access gate, not about interest accrual or
/// reserve-factor mechanics.
interface IVBep20ReserveFactorSetter {
    function _setReserveFactor(
        uint256 newReserveFactorMantissa_
    ) external returns (uint256);
}

/**
 * @title VenusUpgradeabilityTest
 * @notice Validates the claim behind claim_id
 *         VBEP20DELEGATOR-_BECOMEIMPLEMENTATION-IMPLEMENTATION-_SETIMPLEMENTATION
 *         (Node07 finding UPGRADEABILITY-01): that VBep20Delegator's
 *         implementation pointer can only be changed by the admin --
 *         i.e. the admin-gate that, per Node07's architectural_rationale,
 *         effectively grants the admin full behavioural control over
 *         the delegator's storage and logic via delegatecall.
 *
 * @dev This is a permission-boundary test, not a historical-state test
 *      -- unlike VenusDonationAttack.t.sol, there is no reason to pin a
 *      specific pre-patch block here; the admin gate is a current,
 *      ongoing architectural property, not something tied to the March
 *      2026 incident. Forks at the current chain tip rather than a
 *      fixed historical block.
 *
 * Reading the result:
 *   PASS (revert observed)     -> claim SUPPORTED: only the admin can
 *                                  change the implementation, as
 *                                  described.
 *   FAIL (no revert / succeeds)-> claim CONTRADICTED: a non-admin
 *                                  successfully changed the
 *                                  implementation. This would itself be
 *                                  a serious, immediately-reportable
 *                                  finding, not just a failed test --
 *                                  do not treat it as a fork/setup
 *                                  problem without first confirming
 *                                  VTHE's actual current admin address
 *                                  independently.
 */
contract VenusUpgradeabilityTest is Test {

    address constant VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f; // Venus official docs, BNB Chain Mainnet > Core Pool -- same address used throughout this project

    function setUp() public {

        require(VTHE != address(0), "VTHE not set -- fill in before running");

        vm.createSelectFork(vm.envString("BSC_RPC_URL"));
    }

    /// @notice CORE CLAIM TEST -- maps to claim_id
    ///         VBEP20DELEGATOR-_BECOMEIMPLEMENTATION-IMPLEMENTATION-_SETIMPLEMENTATION
    function test_NonAdminCannotSetImplementation() public {

        address randomCaller =
            makeAddr("randomNonAdminCaller");

        vm.prank(randomCaller);

        vm.expectRevert(
            bytes("VBep20Delegator::_setImplementation: Caller must be admin")
        );

        IVBep20DelegatorAdmin(VTHE)._setImplementation(
            address(0x1),
            false,
            ""
        );
    }
}

/**
 * @title VenusAccessControlManagerTest
 * @notice Validates the claim behind claim_id
 *         VBEP20DELEGATOR-ACCESSCONTROLMANAGER-ENSUREALLOWED-ISALLOWEDTOCALL
 *         (Node07 finding ACCESS-CONTROL-01): that governance-sensitive
 *         VToken functions are gated by an external AccessControlManager
 *         via ensureAllowed(functionSig)/isAllowedToCall(...), not by a
 *         simpler local check.
 *
 * @dev Same reasoning as VenusUpgradeabilityTest: this is a current
 *      permission-boundary property, not tied to the March 2026
 *      incident, so no historical block is pinned. Targets
 *      _setReserveFactor(uint256) specifically because its access
 *      check is the very first thing the function does -- see the
 *      interface doc-comment above for the verified source.
 *
 * Reading the result:
 *   PASS (revert "access denied") -> claim SUPPORTED: the
 *         AccessControlManager is a real, live gate on this function
 *         for an arbitrary, unpermissioned caller.
 *   FAIL (no revert / succeeds)   -> claim CONTRADICTED: an arbitrary
 *         random address was allowed to call a governance-sensitive
 *         setter. Treat as a serious, immediately-reportable finding,
 *         not a test-setup problem -- though first double check this
 *         wasn't caused by accrueInterest() or another downstream call
 *         reverting for an unrelated reason before the access check
 *         even mattered (unlikely here since ensureAllowed() runs
 *         first, but worth eliminating before concluding CONTRADICTED).
 */
contract VenusAccessControlManagerTest is Test {

    address constant VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f; // Venus official docs, BNB Chain Mainnet > Core Pool -- same address used throughout this project

    function setUp() public {

        require(VTHE != address(0), "VTHE not set -- fill in before running");

        vm.createSelectFork(vm.envString("BSC_RPC_URL"));
    }

    /// @notice CORE CLAIM TEST -- maps to claim_id
    ///         VBEP20DELEGATOR-ACCESSCONTROLMANAGER-ENSUREALLOWED-ISALLOWEDTOCALL
    function test_RandomCallerCannotSetReserveFactor() public {

        address randomCaller =
            makeAddr("randomUnpermissionedCaller");

        vm.prank(randomCaller);

        vm.expectRevert(
            bytes("access denied")
        );

        IVBep20ReserveFactorSetter(VTHE)._setReserveFactor(
            1e17
        );
    }
}
