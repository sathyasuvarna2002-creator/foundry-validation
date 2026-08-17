// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Verified
/// directly against the real, live source on Ethereum mainnet -- fetched
/// fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   function setPoolImpl(address newPoolImpl) external override onlyOwner {
///       address oldPoolImpl = _getProxyImplementation(POOL);
///       _updateImpl(POOL, newPoolImpl);
///       emit PoolUpdated(oldPoolImpl, newPoolImpl);
///   }
///
/// `onlyOwner` resolves to aave-v3-origin's own vendored
/// dependencies/openzeppelin/contracts/Ownable.sol (NOT a standard OZ
/// import path), read directly this session:
///
///   modifier onlyOwner() {
///       require(_owner == _msgSender(), 'Ownable: caller is not the owner');
///       _;
///   }
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/configuration/PoolAddressesProvider.sol
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/dependencies/openzeppelin/contracts/Ownable.sol
interface IPoolAddressesProviderGate {
    function setPoolImpl(address newPoolImpl) external;
}

/// @dev Minimal interface for reading back the proxy's implementation
/// after an authorized change. Verified against
/// src/contracts/misc/aave-upgradeability/BaseImmutableAdminUpgradeabilityProxy.sol:
///
///   function implementation() external ifAdmin returns (address) { ... }
///
/// `ifAdmin` means only the proxy's ADMIN (the PoolAddressesProvider
/// CONTRACT itself, not its owner EOA -- proxies deploy themselves as
/// their own admin in this pattern) can call this and get a real answer;
/// any other caller is routed to the underlying implementation instead.
/// So verifying the swap took effect requires pranking as the
/// AddressesProvider contract, not the owner, for this one read-back call.
interface IUpgradeabilityProxyGate {
    function implementation() external returns (address);
}

/// @dev A minimal, real, deployed dummy implementation contract for the
/// authorized-success test. Two real requirements were discovered by
/// actually running this test against the live fork (not assumed up
/// front): PoolAddressesProvider._updateImpl always calls
/// `abi.encodeWithSignature('initialize(address)', address(this))` as
/// part of the upgrade (confirmed directly in the real source), and the
/// proxy separately requires the new implementation to actually be a
/// contract (a plain address, as produced by makeAddr(), has no code and
/// was rejected with "Cannot set a proxy implementation to a non-contract
/// address" on the first real run of this test). This contract satisfies
/// both: it has real bytecode, and its initialize(address) is a
/// deliberate no-op so the delegatecall the upgrade performs succeeds
/// cleanly regardless of the live Pool's existing storage layout.
contract DummyPoolImplementation {
    function initialize(address) external {}
}

/**
 * @title AaveUpgradeableProxyControlTest
 * @notice Executes the L3 BEHAVIOURAL predicate F01-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F01
 *         "Upgradeable Proxy Control Risk":
 *
 *           claim: "An authorized implementation or registry update changes
 *                    effective runtime wiring."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev UPDATED: now executes BOTH halves of the claim. The unauthorized
 *      half (below) was the original scope. The authorized-success half
 *      was added once the real owner address was confirmed live via
 *      `cast call ... owner()(address)` (2026-08-15):
 *      0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A. `vm.prank` only
 *      changes msg.sender inside the local fork -- it never uses or
 *      needs that address's real private key, so this is not
 *      "impersonating Aave Governance" in any real-world sense, just
 *      simulating the call locally to observe the real, disposable-fork
 *      effect.
 *
 *      Notable, disclosed observation: this same address
 *      (0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A) is BOTH
 *      PoolAddressesProvider's Ownable owner AND (confirmed via a
 *      separate `hasRole` call) ACLManager's DEFAULT_ADMIN_ROLE holder --
 *      i.e. the same single address ultimately controls the registry
 *      (F01/F02) and the entire ACL system (F03). This is real,
 *      independently confirmed evidence directly supporting the
 *      "concentration" framing common to F01-F03, not an assumption.
 *
 *      setPoolImpl(address) was chosen over the other five onlyOwner
 *      setters on PoolAddressesProvider (setMarketId, setAddress,
 *      setACLManager, setACLAdmin, setPriceOracleSentinel,
 *      setPoolDataProvider) because it is the most direct expression of
 *      "upgradeable proxy control": it is the exact call path that
 *      repoints the Pool proxy to a new implementation contract.
 *
 *      Address verified two ways: bgd-labs/aave-address-book
 *      (AaveV3Ethereum.sol, POOL_ADDRESSES_PROVIDER, fetched fresh this
 *      session) and cross-checked against the same address already used
 *      and verified in AavePoolConfiguratorAuthority.t.sol's own
 *      comments (ADDRESSES_PROVIDER resolved via the live Node 13 (Aave)
 *      v2.7 runtime evidence).
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert 'Ownable: caller is not the owner') -> F01-P04's
 *         unauthorized half is SUPPORTED: an arbitrary caller cannot
 *         repoint the Pool implementation. Feed back into Node 13/16 as
 *         executed EXPERIMENT evidence.
 *   FAIL -> CONTRADICTED: an unpermissioned address successfully
 *         reassigned the live Pool implementation. Rule out fork/RPC
 *         misconfiguration first, then treat as an immediately
 *         reportable critical finding.
 */
contract AaveUpgradeableProxyControlTest is Test {

    // Aave V3 Ethereum mainnet PoolAddressesProvider. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol.
    address constant AAVE_ADDRESSES_PROVIDER = 0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e;

    // Aave V3 Ethereum mainnet Pool proxy (same address verified in
    // AavePoolConfiguratorAuthority.t.sol and AaveUmbrellaDeficitAuthority.t.sol).
    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;

    // Real owner of PoolAddressesProvider -- confirmed live this session via
    // `cast call 0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e "owner()(address)" --rpc-url $ETH_RPC_URL`,
    // not assumed from static source.
    address constant REAL_OWNER = 0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A;

    function setUp() public {
        vm.createSelectFork(_resolveRpcUrl());
    }

    /// @dev See AavePoolConfiguratorAuthority.t.sol for the full rationale
    /// behind this fallback chain (this repo's server.js injects the fork
    /// URL as BSC_RPC_URL for every protocol, a historical naming artifact).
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
    ///         predicate F01-P04 (Node 13 Aave v2.7).
    function test_NonOwnerCannotSetPoolImplementation() public {
        address randomCaller = makeAddr("randomNonOwnerCaller");

        vm.prank(randomCaller);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));

        IPoolAddressesProviderGate(AAVE_ADDRESSES_PROVIDER)
            .setPoolImpl(address(0xdEaD));
    }

    /// @notice AUTHORIZED-SUCCESS HALF of predicate F01-P04. Pranks as the
    ///         real, live-confirmed owner, performs the swap, then reads
    ///         the proxy's implementation slot back (pranking as the
    ///         AddressesProvider contract itself, the proxy's real admin)
    ///         to prove the change genuinely took effect -- not just that
    ///         the call didn't revert.
    function test_OwnerCanSetPoolImplementation() public {
        address newImpl = address(new DummyPoolImplementation());

        vm.prank(REAL_OWNER);
        IPoolAddressesProviderGate(AAVE_ADDRESSES_PROVIDER).setPoolImpl(newImpl);

        vm.prank(AAVE_ADDRESSES_PROVIDER);
        address readBack = IUpgradeabilityProxyGate(AAVE_POOL).implementation();

        assertEq(readBack, newImpl, "Pool proxy's implementation slot did not update to the new address");
    }
}
