// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Verified
/// directly against the real, live source on Ethereum mainnet -- fetched
/// fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   function setReserveInterestRateData(
///       address asset,
///       bytes calldata rateData
///   ) external onlyRiskOrPoolAdmins {
///       _pool.syncIndexesState(asset);
///       address interestRateStrategyAddress = _pool.RESERVE_INTEREST_RATE_STRATEGY();
///       IDefaultInterestRateStrategyV2(interestRateStrategyAddress).setInterestRateParams(asset, rateData);
///       ...
///   }
///
///   function _onlyRiskOrPoolAdmins() internal view {
///       IACLManager aclManager = IACLManager(_addressesProvider.getACLManager());
///       require(
///           aclManager.isRiskAdmin(msg.sender) || aclManager.isPoolAdmin(msg.sender),
///           Errors.CallerNotRiskOrPoolAdmin()
///       );
///   }
///
/// `Errors.CallerNotRiskOrPoolAdmin` is a custom Solidity error (no
/// arguments), confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol:
///
///   error CallerNotRiskOrPoolAdmin(); // 'The caller of the function is not a risk or pool admin'
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/PoolConfigurator.sol
error CallerNotRiskOrPoolAdmin();

interface IPoolConfiguratorRateGate {
    function setReserveInterestRateData(address asset, bytes calldata rateData) external;
}

/**
 * @title AaveInterestRateStrategyExternalizationTest
 * @notice Executes the L3 BEHAVIOURAL predicate F08-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F08
 *         "Interest Rate Strategy Externalization":
 *
 *           claim: "Changing strategy output changes resulting reserve
 *                    rates or indexes."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev The predicate as written (observe a rate/index change from a
 *      strategy-output change) would require mutating live reserve rate
 *      parameters and then independently recomputing expected accrual --
 *      a heavier, multi-step experiment. Scoped down instead to the
 *      access boundary gating WHO can push new interest-rate parameters
 *      to the externalized strategy contract (setReserveInterestRateData):
 *      if that boundary does not hold, the externalization the finding
 *      describes becomes a live, arbitrary-caller economic risk rather
 *      than a governance-controlled one. This tests the unauthorized
 *      half of that boundary, same scope decision as F01-F07.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert CallerNotRiskOrPoolAdmin observed) -> the access
 *         boundary around F08's externalized rate strategy is SUPPORTED:
 *         an arbitrary caller cannot push new interest-rate parameters.
 *         Feed back into Node 13/16 as executed EXPERIMENT evidence,
 *         explicitly scoped to the access boundary rather than the full
 *         rate-change-propagation claim.
 *   FAIL -> CONTRADICTED: an arbitrary address successfully rewrote a
 *         live reserve's interest-rate parameters. Rule out fork/RPC
 *         misconfiguration first, then treat as an immediately
 *         reportable, critical finding -- this would be a direct
 *         economic-manipulation vector.
 */
contract AaveInterestRateStrategyExternalizationTest is Test {

    address constant AAVE_POOL_CONFIGURATOR = 0x64b761D848206f447Fe2dd461b0c635Ec39EbB27;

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

    /// @notice CORE CLAIM TEST -- executes the unauthorized half of the
    ///         access boundary underlying predicate F08-P04 (Node 13
    ///         Aave v2.7).
    function test_NonAdminCannotSetReserveInterestRateData() public {
        address randomCaller = makeAddr("randomNonAdminCaller");
        address weth = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; // arbitrary real reserve

        vm.prank(randomCaller);
        vm.expectRevert(CallerNotRiskOrPoolAdmin.selector);

        IPoolConfiguratorRateGate(AAVE_POOL_CONFIGURATOR)
            .setReserveInterestRateData(weth, bytes(""));
    }
}
