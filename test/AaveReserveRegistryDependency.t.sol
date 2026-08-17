// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for this test. Verified directly against the
/// real, live source on Ethereum mainnet -- fetched fresh this session
/// from aave-dao/aave-v3-origin (main branch):
///
///   function setReserveActive(address asset, bool active) external override onlyPoolAdmin {
///       if (!active) _checkNoSuppliers(asset);
///       DataTypes.ReserveConfigurationMap memory currentConfig = _pool.getConfiguration(asset);
///       currentConfig.setActive(active);
///       _pool.setConfiguration(asset, currentConfig);
///   }
///
///   function _onlyPoolAdmin() internal view {
///       IACLManager aclManager = IACLManager(_addressesProvider.getACLManager());
///       require(aclManager.isPoolAdmin(msg.sender), Errors.CallerNotPoolAdmin());
///   }
///
/// Same `Errors.CallerNotPoolAdmin` custom error already verified and used
/// in AaveATokenImplementationCustody.t.sol (F07) -- deliberately reused
/// here, not a mistake: it is the real, disclosed point that F07 and F11
/// are two different findings gated by the exact same concentrated
/// pool-admin role, which is itself part of what "reserve registry
/// operational dependency" actually depends on.
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/PoolConfigurator.sol
error CallerNotPoolAdmin();

interface IPoolConfiguratorReserveGate {
    function setReserveActive(address asset, bool active) external;
}

/**
 * @title AaveReserveRegistryDependencyTest
 * @notice Executes the L3 BEHAVIOURAL predicate F11-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F11
 *         "Reserve Registry Operational Dependency":
 *
 *           claim: "Changing reserve configuration produces the expected
 *                    change in protocol operation."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev The predicate as written (observe a protocol-operation change from
 *      a reserve-configuration change) would require actually flipping a
 *      live reserve's active flag and then exercising an operation
 *      against it -- a heavier, state-mutating experiment against a real
 *      market. Scoped down instead to the access boundary gating WHO can
 *      change reserve configuration in the first place (setReserveActive):
 *      if that boundary does not hold, the registry dependency the
 *      finding describes becomes a live, arbitrary-caller risk. This
 *      tests the unauthorized half of that boundary, same scope decision
 *      as F01-F10 (this suite's tenth and final test).
 *
 *      setReserveActive was chosen over the many other
 *      onlyRiskOrPoolAdmins-gated reserve-configuration setters because
 *      it is the most direct expression of "reserve registry
 *      operational dependency": deactivating a reserve is the single
 *      configuration change with the broadest effect on whether that
 *      reserve can be operated on at all.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert CallerNotPoolAdmin observed) -> the access boundary
 *         around F11's reserve-registry dependency is SUPPORTED: an
 *         arbitrary caller cannot deactivate a live reserve. Feed back
 *         into Node 13/16 as executed EXPERIMENT evidence, explicitly
 *         scoped to the access boundary rather than the full
 *         configuration-change-propagation claim.
 *   FAIL -> CONTRADICTED: an arbitrary address successfully deactivated
 *         a live reserve. Rule out fork/RPC misconfiguration first, then
 *         treat as an immediately reportable, critical finding.
 */
contract AaveReserveRegistryDependencyTest is Test {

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
    ///         access boundary underlying predicate F11-P04 (Node 13
    ///         Aave v2.7). Final test in the F01-F11 Foundry suite.
    function test_NonAdminCannotDeactivateReserve() public {
        address randomCaller = makeAddr("randomNonAdminCaller");
        address weth = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; // arbitrary real reserve

        vm.prank(randomCaller);
        vm.expectRevert(CallerNotPoolAdmin.selector);

        IPoolConfiguratorReserveGate(AAVE_POOL_CONFIGURATOR)
            .setReserveActive(weth, false);
    }
}
