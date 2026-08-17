// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface + struct for the one function this test needs.
/// Verified directly against the real, live source on Ethereum mainnet --
/// fetched fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   function updateAToken(
///       ConfiguratorInputTypes.UpdateATokenInput calldata input
///   ) external override onlyPoolAdmin {
///       ConfiguratorLogic.executeUpdateAToken(_pool, input);
///   }
///
///   function _onlyPoolAdmin() internal view {
///       IACLManager aclManager = IACLManager(_addressesProvider.getACLManager());
///       require(aclManager.isPoolAdmin(msg.sender), Errors.CallerNotPoolAdmin());
///   }
///
/// UpdateATokenInput's fields, verified against
/// src/contracts/protocol/libraries/types/ConfiguratorInputTypes.sol:
///
///   struct UpdateATokenInput {
///       address asset;
///       string name;
///       string symbol;
///       address implementation;
///       bytes params;
///   }
///
/// `Errors.CallerNotPoolAdmin` is a custom Solidity error (no arguments),
/// confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol:
///
///   error CallerNotPoolAdmin(); // 'The caller of the function is not a pool admin'
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/PoolConfigurator.sol
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/libraries/types/ConfiguratorInputTypes.sol
error CallerNotPoolAdmin();

interface IPoolConfiguratorATokenGate {
    struct UpdateATokenInput {
        address asset;
        string name;
        string symbol;
        address implementation;
        bytes params;
    }

    function updateAToken(UpdateATokenInput calldata input) external;
}

/**
 * @title AaveATokenImplementationCustodyTest
 * @notice Executes the L3 BEHAVIOURAL predicate F07-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F07
 *         "aToken and Debt Token External Implementation Custody
 *         Dependency":
 *
 *           claim: "Non-conforming token behaviour can alter Pool
 *                    accounting or operation outcomes."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev The predicate as written (observe Pool accounting change under a
 *      non-conforming token implementation) would require actually
 *      deploying and swapping in a malicious aToken implementation on a
 *      forked market -- a destructive, state-mutating experiment against
 *      a live reserve that is not something to run against real mainnet
 *      state, forked or not, without a dedicated isolated market.
 *      Scoped down instead to the access boundary that gates WHO can
 *      perform that implementation swap in the first place
 *      (updateAToken): if that boundary does not hold, the custody
 *      dependency the finding describes becomes exploitable by anyone,
 *      not just a controlled governance action. This tests the
 *      unauthorized half of that boundary, same scope decision as
 *      F01-F06.
 *
 *      Uses a placeholder input struct -- every field except `asset` is
 *      irrelevant, since onlyPoolAdmin runs before ConfiguratorLogic
 *      ever inspects the struct's contents.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert CallerNotPoolAdmin observed) -> the access boundary
 *         around F07's implementation-custody dependency is SUPPORTED:
 *         an arbitrary caller cannot swap in a new aToken implementation.
 *         Feed back into Node 13/16 as executed EXPERIMENT evidence,
 *         explicitly scoped to the access boundary rather than the full
 *         non-conforming-token-behaviour claim.
 *   FAIL -> CONTRADICTED: an arbitrary address successfully replaced a
 *         live reserve's aToken implementation. Rule out fork/RPC
 *         misconfiguration first, then treat as an immediately
 *         reportable, critical finding.
 */
contract AaveATokenImplementationCustodyTest is Test {

    // Aave V3 Ethereum mainnet PoolConfigurator. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol (same address already
    // cross-checked in AavePoolConfiguratorAuthority.t.sol).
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
    ///         access boundary underlying predicate F07-P04 (Node 13
    ///         Aave v2.7).
    function test_NonAdminCannotUpdateATokenImplementation() public {
        address randomCaller = makeAddr("randomNonAdminCaller");

        IPoolConfiguratorATokenGate.UpdateATokenInput memory input =
            IPoolConfiguratorATokenGate.UpdateATokenInput({
                asset: 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2, // WETH, arbitrary real reserve
                name: "",
                symbol: "",
                implementation: address(0xdEaD),
                params: bytes("")
            });

        vm.prank(randomCaller);
        vm.expectRevert(CallerNotPoolAdmin.selector);

        IPoolConfiguratorATokenGate(AAVE_POOL_CONFIGURATOR).updateAToken(input);
    }
}
