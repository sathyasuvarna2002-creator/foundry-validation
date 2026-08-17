// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Verified
/// directly against the real, live source on Ethereum mainnet -- fetched
/// fresh this session from aave-dao/aave-v3-origin (main branch):
///
///   function addPoolAdmin(address admin) external override {
///       grantRole(POOL_ADMIN_ROLE, admin);
///   }
///
/// grantRole is inherited, unmodified, from ACLManager's vendored
/// dependencies/openzeppelin/contracts/AccessControl.sol:
///
///   function grantRole(bytes32 role, address account)
///       public virtual override onlyRole(getRoleAdmin(role)) {
///       _grantRole(role, account);
///   }
///
///   function _checkRole(bytes32 role, address account) internal view {
///       if (!hasRole(role, account)) {
///           revert(string(abi.encodePacked(
///               'AccessControl: account ', Strings.toHexString(uint160(account), 20),
///               ' is missing role ', Strings.toHexString(uint256(role), 32)
///           )));
///       }
///   }
///
/// ACLManager's constructor only calls `_setupRole(DEFAULT_ADMIN_ROLE, aclAdmin)`
/// -- it never calls setRoleAdmin for POOL_ADMIN_ROLE, so
/// getRoleAdmin(POOL_ADMIN_ROLE) remains OZ AccessControl's default,
/// DEFAULT_ADMIN_ROLE = 0x00 (verified directly in the vendored
/// AccessControl.sol: `bytes32 public constant DEFAULT_ADMIN_ROLE = 0x00;`).
/// So an arbitrary caller must be checked against role 0x00, not
/// POOL_ADMIN_ROLE itself -- reflected in the expected revert message built
/// below.
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/configuration/ACLManager.sol
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/dependencies/openzeppelin/contracts/AccessControl.sol
interface IACLManagerGate {
    function addPoolAdmin(address admin) external;
    function isPoolAdmin(address admin) external view returns (bool);
}

/**
 * @title AaveACLManagerRoleConcentrationTest
 * @notice Executes the L3 BEHAVIOURAL predicate F03-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F03
 *         "ACL Manager Role Concentration":
 *
 *           claim: "Unauthorized callers are rejected while authorized
 *                    callers can execute guarded operations."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev UPDATED: now executes BOTH halves. The authorized-success half
 *      pranks as the real DEFAULT_ADMIN_ROLE holder,
 *      0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A -- confirmed live this
 *      session via `cast call ... hasRole(bytes32,address)(bool)` with
 *      role=0x0, which returned true. This is the SAME address confirmed
 *      as PoolAddressesProvider's Ownable owner in
 *      AaveUpgradeableProxyControl.t.sol -- real, independently confirmed
 *      evidence that one address controls both the registry and the ACL
 *      system, directly supporting F01-F03's shared "concentration" framing.
 *
 *      addPoolAdmin was chosen over the other role-granting
 *      functions (addRiskAdmin, addEmergencyAdmin, addFlashBorrower,
 *      addBridge, addAssetListingAdmin) because POOL_ADMIN_ROLE is the
 *      single most powerful role ACLManager mints -- it is the role
 *      required by most of PoolConfigurator's onlyPoolAdmin-gated
 *      functions (see F07/F08/F11's own tests).
 *
 *      The expected revert string is computed at test time from the real
 *      caller address and DEFAULT_ADMIN_ROLE (0x00), using a local
 *      reimplementation of OZ's Strings.toHexString(value, length) --
 *      copied algorithm-for-algorithm from the vendored Strings.sol read
 *      this session, not approximated. This repo has no OZ package
 *      installed as a lib (only forge-std is vendored, see
 *      FoundryValidation/.gitmodules), so the real library file cannot be
 *      imported directly; reproducing the exact algorithm keeps the exact
 *      match without adding a new dependency.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert matches the computed AccessControl message) ->
 *         F03-P04's unauthorized half is SUPPORTED: an arbitrary caller
 *         cannot grant itself or others the pool-admin role. Feed back
 *         into Node 13/16 as executed EXPERIMENT evidence.
 *   FAIL -> CONTRADICTED: an unpermissioned address successfully
 *         minted a privileged role. Rule out fork/RPC misconfiguration
 *         first, then treat as an immediately reportable critical
 *         finding.
 */
contract AaveACLManagerRoleConcentrationTest is Test {

    // Aave V3 Ethereum mainnet ACLManager. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol.
    address constant AAVE_ACL_MANAGER = 0xc2aaCf6553D20d1e9d78E365AAba8032af9c85b0;

    bytes32 constant DEFAULT_ADMIN_ROLE = 0x00;

    // Confirmed live this session via cast call hasRole(0x0, ...) -> true.
    address constant REAL_ADMIN = 0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A;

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

    /// @dev Local copy of OZ Strings.toHexString(uint256 value, uint256 length),
    /// algorithm verified against the real vendored Strings.sol this session.
    function _toHexStringFixed(uint256 value, uint256 length) internal pure returns (string memory) {
        bytes16 hexSymbols = "0123456789abcdef";
        bytes memory buffer = new bytes(2 * length + 2);
        buffer[0] = "0";
        buffer[1] = "x";
        for (uint256 i = 2 * length + 1; i > 1; --i) {
            buffer[i] = hexSymbols[value & 0xf];
            value >>= 4;
        }
        require(value == 0, "Strings: hex length insufficient");
        return string(buffer);
    }

    /// @notice CORE CLAIM TEST -- executes the unauthorized half of
    ///         predicate F03-P04 (Node 13 Aave v2.7).
    function test_NonAdminCannotAddPoolAdmin() public {
        address randomCaller = makeAddr("randomNonAdminCaller");

        string memory expectedRevert = string(
            abi.encodePacked(
                "AccessControl: account ",
                _toHexStringFixed(uint160(randomCaller), 20),
                " is missing role ",
                _toHexStringFixed(uint256(DEFAULT_ADMIN_ROLE), 32)
            )
        );

        vm.prank(randomCaller);
        vm.expectRevert(bytes(expectedRevert));

        IACLManagerGate(AAVE_ACL_MANAGER).addPoolAdmin(randomCaller);
    }

    /// @notice AUTHORIZED-SUCCESS HALF of predicate F03-P04. Pranks as the
    ///         real, live-confirmed DEFAULT_ADMIN_ROLE holder, grants
    ///         POOL_ADMIN_ROLE to a fresh test address, then confirms via
    ///         isPoolAdmin that the role genuinely took effect.
    function test_AdminCanAddPoolAdmin() public {
        address newAdmin = makeAddr("newTestPoolAdmin");

        vm.prank(REAL_ADMIN);
        IACLManagerGate(AAVE_ACL_MANAGER).addPoolAdmin(newAdmin);

        bool isAdmin = IACLManagerGate(AAVE_ACL_MANAGER).isPoolAdmin(newAdmin);
        assertTrue(isAdmin, "New address was not granted POOL_ADMIN_ROLE");
    }
}
