// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Verified
/// directly against the real, live source on Ethereum mainnet -- fetched
/// fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   function setAddress(bytes32 id, address newAddress) external override onlyOwner {
///       _addresses[id] = newAddress;
///       emit AddressSet(id, newAddress);
///   }
///
/// Same onlyOwner gate as PoolAddressesProvider.setPoolImpl (see
/// AaveUpgradeableProxyControl.t.sol) -- deliberately reused here, not a
/// mistake: it is the real, disclosed point of F02's finding that a single
/// owner key controls the entire address registry, not just the Pool
/// proxy's implementation slot.
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/configuration/PoolAddressesProvider.sol
interface IPoolAddressesProviderRegistryGate {
    function setAddress(bytes32 id, address newAddress) external;
    function getAddress(bytes32 id) external view returns (address);
}

/**
 * @title AaveRegistryCentralisationTest
 * @notice Executes the L3 BEHAVIOURAL predicate F02-P03 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F02
 *         "Registry Centralisation Risk":
 *
 *           claim: "Authorized registry mutation changes the resolved
 *                    protocol component."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev UPDATED: now executes BOTH halves. Targets the generic registry
 *      setter (setAddress) rather than one of the named convenience
 *      setters (setPriceOracle, setACLManager, ...) because it is the
 *      mechanism that lets governance register or reassign *any* protocol
 *      component by id -- the clearest expression of "registry
 *      centralisation."
 *
 *      Unauthorized half (below): id used is PRICE_ORACLE's registry key
 *      (keccak256("PRICE_ORACLE")), illustrative -- the access check
 *      reverts before the id is ever inspected, so any bytes32 id would
 *      produce the same result.
 *
 *      Authorized-success half: uses a dedicated, unused test id
 *      (keccak256("AAVE_REGISTRY_CENTRALISATION_TEST_SLOT")) rather than
 *      a real live id like PRICE_ORACLE, so this test never risks
 *      corrupting a registry slot that other logic in the same forked
 *      call graph might read during the same test run. Pranks as the
 *      real owner (0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A, confirmed
 *      live via `cast call ... owner()(address)` -- see
 *      AaveUpgradeableProxyControl.t.sol for the same confirmation and
 *      the disclosed observation that this address also holds
 *      ACLManager's DEFAULT_ADMIN_ROLE).
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert 'Ownable: caller is not the owner') -> F02-P03's
 *         unauthorized half is SUPPORTED: an arbitrary caller cannot
 *         reassign a registry entry. Feed back into Node 13/16 as
 *         executed EXPERIMENT evidence.
 *   FAIL -> CONTRADICTED: an unpermissioned address successfully
 *         rewrote a live registry entry. Rule out fork/RPC
 *         misconfiguration first, then treat as an immediately
 *         reportable critical finding.
 */
contract AaveRegistryCentralisationTest is Test {

    address constant AAVE_ADDRESSES_PROVIDER = 0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e;

    // Confirmed live this session via cast call -- see file header comment.
    address constant REAL_OWNER = 0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A;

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
    ///         predicate F02-P03 (Node 13 Aave v2.7).
    function test_NonOwnerCannotSetRegistryAddress() public {
        address randomCaller = makeAddr("randomNonOwnerCaller");
        bytes32 priceOracleId = keccak256("PRICE_ORACLE");

        vm.prank(randomCaller);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));

        IPoolAddressesProviderRegistryGate(AAVE_ADDRESSES_PROVIDER)
            .setAddress(priceOracleId, address(0xdEaD));
    }

    /// @notice AUTHORIZED-SUCCESS HALF of predicate F02-P03. Pranks as the
    ///         real owner, writes a dedicated test registry slot, then
    ///         reads it back via the public getAddress getter to prove
    ///         the mutation genuinely took effect.
    function test_OwnerCanSetRegistryAddress() public {
        bytes32 testSlotId = keccak256("AAVE_REGISTRY_CENTRALISATION_TEST_SLOT");
        address newAddress = makeAddr("newRegistryTestAddress");

        vm.prank(REAL_OWNER);
        IPoolAddressesProviderRegistryGate(AAVE_ADDRESSES_PROVIDER)
            .setAddress(testSlotId, newAddress);

        address readBack = IPoolAddressesProviderRegistryGate(AAVE_ADDRESSES_PROVIDER)
            .getAddress(testSlotId);

        assertEq(readBack, newAddress, "Registry slot did not update to the new address");
    }
}
