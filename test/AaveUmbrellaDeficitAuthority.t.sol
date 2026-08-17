// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Verified
/// directly against the real, live source on Ethereum mainnet -- fetched
/// fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   modifier onlyUmbrella() {
///       require(ADDRESSES_PROVIDER.getAddress(UMBRELLA) == _msgSender(), Errors.CallerNotUmbrella());
///       _;
///   }
///
///   function eliminateReserveDeficit(
///       address asset,
///       uint256 amount
///   ) external override onlyUmbrella returns (uint256) {
///       return LiquidationLogic.executeEliminateDeficit(...);
///   }
///
/// `Errors.CallerNotUmbrella` is a custom Solidity error (no arguments),
/// confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol:
///
///   error CallerNotUmbrella(); // 'The caller of the function is not the umbrella contract'
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/Pool.sol
error CallerNotUmbrella();

interface IAavePoolUmbrellaGate {
    function eliminateReserveDeficit(address asset, uint256 amount) external returns (uint256);
}

/**
 * @title AaveUmbrellaDeficitAuthorityTest
 * @notice Executes the L3 BEHAVIOURAL predicate F05-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F05
 *         "Umbrella Exclusive Deficit Elimination Authority" -- the
 *         session's flagship finding, the one real, disclosed CONFLICT
 *         case between LLM confidence (0.9) and deterministic evidence
 *         (K=0.225, BetP=0.9516), independently tied to the real Kelp
 *         DAO/rsETH incident (April 2026, ~$123.7-230.1M in Aave bad-debt
 *         exposure that Umbrella was never triggered for):
 *
 *           claim: "Only the authorized Umbrella identity can execute the
 *                    privileged operation."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev Executes only the UNAUTHORIZED half, same scope decision as
 *      F01-F04. This does NOT retest or resolve the F05 conflict itself
 *      (that conflict is about whether reserve-deficit functionality is
 *      *correctly delegated and monitored*, not about whether the
 *      onlyUmbrella gate exists -- the gate's existence was already
 *      SOURCE_RELATIONSHIP-mapped at L2). What this test adds is real,
 *      executed L3 evidence that the access boundary itself holds: no
 *      arbitrary address can call eliminateReserveDeficit and bypass
 *      Umbrella. A passing result here strengthens the deterministic
 *      side of F05 without touching the L2 predicates that are the
 *      actual source of the disclosed conflict.
 *
 *      Address (Pool) verified against bgd-labs/aave-address-book
 *      AaveV3Ethereum.sol and cross-checked against the same address
 *      already used in AavePoolConfiguratorAuthority.t.sol (F04).
 *      Parameters (asset, amount) are irrelevant to the outcome -- the
 *      onlyUmbrella check runs before any reserve-state logic, so any
 *      asset address and amount produce the same revert.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert CallerNotUmbrella observed) -> F05-P04's unauthorized
 *         half is SUPPORTED: an arbitrary caller cannot eliminate a
 *         reserve deficit; only the resolved Umbrella contract can. Feed
 *         back into Node 13/16 as executed EXPERIMENT evidence
 *         (validation_result: PASS), which will shift F05's deterministic
 *         mass but will NOT resolve the underlying conflict, since the
 *         conflict lives at the L2 predicate level, not here.
 *   FAIL (no revert / succeeds) -> CONTRADICTED: an arbitrary address
 *         eliminated a live reserve deficit without Umbrella
 *         authorization. Rule out fork/RPC misconfiguration first, then
 *         treat as an immediately reportable critical finding -- this
 *         would materially deepen, not resolve, the F05 conflict.
 */
contract AaveUmbrellaDeficitAuthorityTest is Test {

    // Aave V3 Ethereum mainnet Pool proxy. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol (same address already
    // cross-checked in AavePoolConfiguratorAuthority.t.sol).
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
    ///         predicate F05-P04 (Node 13 Aave v2.7). This is the
    ///         session's flagship finding's own behavioural test.
    function test_NonUmbrellaCannotEliminateReserveDeficit() public {
        address randomCaller = makeAddr("randomNonUmbrellaCaller");

        // Real Aave V3 WETH reserve -- an arbitrary, real, listed asset.
        // The choice of asset does not affect the outcome (see above).
        address weth = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;

        vm.prank(randomCaller);
        vm.expectRevert(CallerNotUmbrella.selector);

        IAavePoolUmbrellaGate(AAVE_POOL).eliminateReserveDeficit(weth, 1);
    }
}
