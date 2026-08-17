// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Signature
/// verified directly against the real, live source on Ethereum mainnet --
/// fetched fresh this session from aave-dao/aave-v3-origin (main branch,
/// v3.6), NOT taken solely from Node07's architectural_evidence paraphrase
/// ("updateFlashloanPremium(...) ... marked onlyPoolConfigurator"), which
/// only confirmed the function's existence and gating, not its exact
/// signature:
///
///   function updateFlashloanPremium(
///       uint128 flashLoanPremium
///   ) external virtual override onlyPoolConfigurator {
///       _flashLoanPremium = flashLoanPremium;
///   }
///
///   modifier onlyPoolConfigurator() {
///       _onlyPoolConfigurator();
///       _;
///   }
///
///   function _onlyPoolConfigurator() internal view virtual {
///       require(
///           ADDRESSES_PROVIDER.getPoolConfigurator() == _msgSender(),
///           Errors.CallerNotPoolConfigurator()
///       );
///   }
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/Pool.sol
interface IAavePoolConfiguratorGate {
    function updateFlashloanPremium(uint128 flashLoanPremium) external;
    function FLASHLOAN_PREMIUM_TOTAL() external view returns (uint128);
}

/// @dev `Errors.CallerNotPoolConfigurator` is a custom Solidity error (no
/// arguments), not a string revert -- confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol in the same repo:
///
///   error CallerNotPoolConfigurator(); // 'The caller of the function is
///                                         not the pool configurator'
///
/// Redeclared locally (same name + same zero-argument signature, so the
/// selector is identical) rather than importing the full Errors library,
/// matching this repo's existing pattern of minimal single-purpose test
/// interfaces (see VenusAccessControl.t.sol).
error CallerNotPoolConfigurator();

/**
 * @title AavePoolConfiguratorAuthorityTest
 * @notice Executes the L3 BEHAVIOURAL predicate F04-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F04
 *         "Pool Configurator Centralised Configuration Authority":
 *
 *           claim: "Unauthorized configuration attempts fail while
 *                    authorized configuration succeeds."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *             ("No executed Foundry experiment supplied. A proposed
 *              experiment is not treated as execution evidence.")
 *
 * @dev UPDATED: now executes BOTH halves. The unauthorized half (below)
 *      confirms an arbitrary caller without the PoolConfigurator role
 *      cannot call a PoolConfigurator-gated function. The authorized-
 *      success half pranks as the real PoolConfigurator CONTRACT address
 *      itself (0x64b761D848206f447Fe2dd461b0c635Ec39EbB27, the only
 *      address ADDRESSES_PROVIDER.getPoolConfigurator() will ever
 *      resolve to) -- this is not "impersonating governance" in any
 *      real-world sense, since vm.prank only changes msg.sender inside
 *      the local, disposable fork and never requires or uses that
 *      contract's real code path or any private key.
 *
 *      updateFlashloanPremium(uint128) was chosen over the other five
 *      onlyPoolConfigurator-gated functions listed in F04's architectural
 *      evidence (initReserve, syncIndexesState, setConfiguration,
 *      configureEModeCategory, setLiquidationGracePeriod) because it is
 *      the simplest: a single uint128 parameter, no asset/struct
 *      arguments to construct, and -- like Venus's _setReserveFactor
 *      test -- its access check is the very first and only thing the
 *      function does before any state write, making this a clean,
 *      side-effect-free permission-boundary test regardless of which
 *      branch runs.
 *
 *      Addresses used below (POOL, and implicitly ADDRESSES_PROVIDER /
 *      POOL_CONFIGURATOR resolved through it) were cross-checked two
 *      ways, not just taken from one source:
 *        1. bgd-labs/aave-address-book (AaveV3Ethereum.sol, fetched
 *           fresh this session) -- the address book referenced by
 *           Aave's own official docs.
 *        2. The real Node 13 (Aave) v2.7 pipeline output's
 *           objective_runtime_evidence.observations, which independently
 *           reports address_provider = 0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e
 *           and pool_configurator = 0x64b761D848206f447Fe2dd461b0c635Ec39EbB27
 *           via a live `cast call` against mainnet -- identical to what
 *           the address book lists. Both sources agree.
 *
 * @dev Not tied to any historical incident -- this is a current, ongoing
 *      architectural property, so this forks at the current chain tip
 *      rather than a pinned historical block (same reasoning as
 *      VenusUpgradeabilityTest / VenusAccessControlManagerTest).
 *
 * Reading the result:
 *   PASS (revert CallerNotPoolConfigurator observed) -> F04-P04's
 *         unauthorized half is SUPPORTED: an arbitrary caller cannot
 *         reconfigure flash-loan premiums; only the resolved
 *         PoolConfigurator can. Feed this back into Node 13/16 as
 *         executed EXPERIMENT evidence (validation_result: PASS,
 *         evidence_source: "Foundry executed experiment", replacing
 *         NOT_TESTED) rather than a proposed one.
 *   FAIL (no revert / succeeds) -> CONTRADICTED: an arbitrary,
 *         unpermissioned address successfully reconfigured a live
 *         protocol parameter. Treat as a serious, immediately
 *         reportable finding, not a test/fork problem -- though first
 *         rule out a fork/RPC misconfiguration (e.g. resolving to the
 *         wrong chain or a stale/cached state) before concluding
 *         CONTRADICTED.
 */
contract AavePoolConfiguratorAuthorityTest is Test {

    // Aave V3 Ethereum mainnet Pool proxy. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol AND cross-checked
    // against this project's own real Node 13 (Aave) v2.7 runtime
    // evidence (both independently agree on ADDRESSES_PROVIDER /
    // POOL_CONFIGURATOR resolving through it).
    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;

    // Real PoolConfigurator -- the ONLY address ADDRESSES_PROVIDER.getPoolConfigurator()
    // will ever resolve to, and therefore the only address that can pass
    // Pool's onlyPoolConfigurator check. This is a contract address, not
    // an EOA -- vm.prank works identically for either, since it only
    // affects msg.sender on the next external call. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol.
    address constant AAVE_POOL_CONFIGURATOR = 0x64b761D848206f447Fe2dd461b0c635Ec39EbB27;

    function setUp() public {

        require(AAVE_POOL != address(0), "AAVE_POOL not set -- fill in before running");

        vm.createSelectFork(_resolveRpcUrl());
    }

    /// @dev This repo's existing infrastructure (server.js) injects the
    /// fork RPC URL under the env var name BSC_RPC_URL for every
    /// protocol it validates, including Aave on Ethereum mainnet --
    /// confirmed by reading server.js directly (a historical naming
    /// artifact from when Venus/BSC was the first protocol wired up,
    /// left generic rather than renamed). Standalone `forge test` runs
    /// of this file are not required to use that name, so this tries
    /// the clearly-named options first and only falls back to
    /// BSC_RPC_URL last, for compatibility with that existing pipeline
    /// without requiring you to set three variables to run this once.
    function _resolveRpcUrl() internal view returns (string memory) {

        string memory url = vm.envOr("ETH_RPC_URL", string(""));

        if (bytes(url).length == 0) {
            url = vm.envOr("MAINNET_RPC_URL", string(""));
        }

        if (bytes(url).length == 0) {
            // Last resort: matches this repo's existing BSC_RPC_URL
            // injection convention (see server.js) -- disclosed here
            // rather than silently assumed, since the name is
            // misleading for a mainnet fork.
            url = vm.envString("BSC_RPC_URL");
        }

        return url;
    }

    /// @notice CORE CLAIM TEST -- executes the unauthorized half of
    ///         predicate F04-P04 (Node 13 Aave v2.7).
    function test_NonConfiguratorCannotUpdateFlashloanPremium() public {

        address randomCaller =
            makeAddr("randomNonPoolConfiguratorCaller");

        vm.prank(randomCaller);

        vm.expectRevert(CallerNotPoolConfigurator.selector);

        // Arbitrary premium value -- irrelevant, since the access check
        // runs before any state write and is expected to revert first.
        IAavePoolConfiguratorGate(AAVE_POOL).updateFlashloanPremium(1234);
    }

    /// @notice AUTHORIZED-SUCCESS HALF of predicate F04-P04. Pranks as the
    ///         real PoolConfigurator contract address, updates the
    ///         flashloan premium to a fresh value, then reads it back via
    ///         the public FLASHLOAN_PREMIUM_TOTAL getter to prove the
    ///         change genuinely took effect.
    function test_ConfiguratorCanUpdateFlashloanPremium() public {
        uint128 newPremium = 42;

        vm.prank(AAVE_POOL_CONFIGURATOR);
        IAavePoolConfiguratorGate(AAVE_POOL).updateFlashloanPremium(newPremium);

        uint128 readBack = IAavePoolConfiguratorGate(AAVE_POOL).FLASHLOAN_PREMIUM_TOTAL();
        assertEq(readBack, newPremium, "Flashloan premium did not update to the new value");
    }
}
