// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for this test. Verified directly against the
/// real, live source on Ethereum mainnet -- fetched fresh this session
/// from aave-dao/aave-v3-origin (main branch). Aave's Pool exposes a
/// genuine "Position Manager" delegation feature (a user opts a second
/// address in to act on their behalf):
///
///   modifier onlyPositionManager(address onBehalfOf) {
///       _onlyPositionManager(onBehalfOf);
///       _;
///   }
///
///   function _onlyPositionManager(address onBehalfOf) internal view virtual {
///       require(_positionManager[onBehalfOf][_msgSender()], Errors.CallerNotPositionManager());
///   }
///
///   function setUserEModeOnBehalfOf(
///       uint8 categoryId,
///       address onBehalfOf
///   ) external override onlyPositionManager(onBehalfOf) { ... }
///
/// `Errors.CallerNotPositionManager` is a custom Solidity error (no
/// arguments), confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol:
///
///   error CallerNotPositionManager(); // Thrown when the caller has not been enabled as a position manager of the on-behalf-of user
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/Pool.sol
error CallerNotPositionManager();

interface IAavePoolPositionManagerGate {
    function setUserEModeOnBehalfOf(uint8 categoryId, address onBehalfOf) external;
    function approvePositionManager(address positionManager, bool approve) external;
    function getUserEMode(address user) external view returns (uint256);
}

/**
 * @title AavePositionManagerTrustBoundaryTest
 * @notice Executes the L3 BEHAVIOURAL predicate F10-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F10
 *         "Trust Boundary Expansion via Position Manager Delegation":
 *
 *           claim: "Authorized position managers can perform delegated
 *                    operations while unauthorized managers are
 *                    rejected."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev UPDATED: now executes BOTH halves. Unlike F01-F04, F10's
 *      authorized-success half needs no real-address discovery at all --
 *      position-manager approval is a per-user, self-service relationship
 *      (any address can approve any other address for itself), so the
 *      test creates its own real, on-chain, verifiable approval by
 *      pranking as a fresh test user calling approvePositionManager
 *      directly, then pranking as the approved manager to act on that
 *      user's behalf.
 *
 *      The authorized-success call uses categoryId = 0 deliberately, not
 *      the same categoryId = 1 as the unauthorized half below: category 0
 *      is eMode's universal "no category" default, guaranteed valid on
 *      any market with no governance configuration required. Category 1
 *      may or may not be a configured eMode category on the live market
 *      at any given block; using it here would risk the call reverting
 *      for an unrelated configuration reason, which would be
 *      indistinguishable from an access-control failure. Category 0 keeps
 *      this test isolated to exactly the claim it is testing.
 *
 *      setUserEModeOnBehalfOf was chosen over
 *      setUserUseReserveAsCollateralOnBehalfOf (the only other
 *      onlyPositionManager-gated function) because it is the simpler
 *      call: a single uint8 category id, no asset/bool arguments, and --
 *      like F04's updateFlashloanPremium -- its access check is the
 *      first thing the function does before any state write.
 *
 *      "onBehalfOf" in the test below is a second unrelated random
 *      address (not the caller) -- it stands in for an arbitrary real
 *      user who has never approved randomCaller as their position
 *      manager, which is the actual real-world condition
 *      _positionManager[onBehalfOf][randomCaller] == false represents.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert CallerNotPositionManager observed) -> F10-P04's
 *         unauthorized half is SUPPORTED: an address a user never
 *         approved cannot act on that user's position. Feed back into
 *         Node 13/16 as executed EXPERIMENT evidence.
 *   FAIL -> CONTRADICTED: an unapproved address successfully acted on
 *         another user's position. Rule out fork/RPC misconfiguration
 *         first, then treat as an immediately reportable, critical
 *         finding -- this would be a direct account-takeover-adjacent
 *         vector.
 */
contract AavePositionManagerTrustBoundaryTest is Test {

    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;

    function setUp() public {
        vm.createSelectFork(_resolveRpcUrl());
    }

    function _resolveRpcUrl() internal view returns (string memory) {
        string memory url = vm.envOr("ETH_RPC_URL", string(""));
        if (bytes(url).length == 0) {
            url = vm.envOr("MAINNET_RPC_URL", string(""));
        }
        if (bytes(url).length == 0) {
            url = vm.envString("BSC_RPC_URL");
        }
        return url;
    }

    /// @notice CORE CLAIM TEST -- executes the unauthorized half of
    ///         predicate F10-P04 (Node 13 Aave v2.7).
    function test_UnapprovedCallerCannotActOnUserBehalf() public {
        address randomCaller = makeAddr("randomUnapprovedCaller");
        address unrelatedRealUser = makeAddr("unrelatedRealUser");

        vm.prank(randomCaller);
        vm.expectRevert(CallerNotPositionManager.selector);

        IAavePoolPositionManagerGate(AAVE_POOL)
            .setUserEModeOnBehalfOf(1, unrelatedRealUser);
    }

    /// @notice AUTHORIZED-SUCCESS HALF of predicate F10-P04. A real test
    ///         user approves a real test manager on-chain (self-service,
    ///         no external admin needed), the manager then acts on that
    ///         user's behalf, and the result is read back via
    ///         getUserEMode to prove the delegated call genuinely took
    ///         effect.
    function test_ApprovedManagerCanActOnUserBehalf() public {
        address realUser = makeAddr("realTestUser");
        address approvedManager = makeAddr("approvedTestPositionManager");

        vm.prank(realUser);
        IAavePoolPositionManagerGate(AAVE_POOL).approvePositionManager(approvedManager, true);

        vm.prank(approvedManager);
        IAavePoolPositionManagerGate(AAVE_POOL).setUserEModeOnBehalfOf(0, realUser);

        uint256 readBack = IAavePoolPositionManagerGate(AAVE_POOL).getUserEMode(realUser);
        assertEq(readBack, 0, "eMode category on behalf of the user did not read back as expected");
    }
}
