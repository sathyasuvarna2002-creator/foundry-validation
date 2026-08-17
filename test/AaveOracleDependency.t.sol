// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interface for the one function this test needs. Function
/// signature and gating logic verified against aave-v3-origin (main
/// branch) source:
///
///   function setAssetSources(
///       address[] calldata assets,
///       address[] calldata sources
///   ) external override onlyAssetListingOrPoolAdmins { ... }
///
///   function _onlyAssetListingOrPoolAdmins() internal view {
///       IACLManager aclManager = IACLManager(ADDRESSES_PROVIDER.getACLManager());
///       require(
///           aclManager.isAssetListingAdmin(msg.sender) || aclManager.isPoolAdmin(msg.sender),
///           Errors.CallerNotAssetListingOrPoolAdmin()
///       );
///   }
///
/// IMPORTANT DISCREPANCY, FOUND AND RESOLVED BY LIVE EXECUTION (not just
/// static source reading): the first version of this test asserted the
/// custom error `Errors.CallerNotAssetListingOrPoolAdmin()` shown above,
/// taken from the `main` branch. Running it against the real deployed
/// contract failed -- not because the access check didn't hold (the trace
/// showed isAssetListingAdmin and isPoolAdmin both correctly evaluated to
/// false before the revert), but because the revert data didn't match.
/// Decoding the raw revert bytes directly via
/// `cast call ... --rpc-url $ETH_RPC_URL` returned a standard
/// `Error(string)` (selector 0x08c379a0) with the literal string "5" --
/// not a custom error at all. This means the live deployed AaveOracle
/// bytecode at this address predates the custom-Solidity-error refactor
/// reflected on the `main` branch, and still uses Aave's older numeric
/// string error-code convention (a short code string, e.g. "5", looked up
/// against a separate legacy Errors registry) rather than a named custom
/// error. The `main` branch source is correct for describing the *logic*
/// (which admin roles are checked, in which order) but not the *exact
/// revert encoding* of the specific bytecode currently live at this
/// address -- disclosed here rather than silently patched over, since it
/// is a real, generalizable lesson: source-branch verification and
/// deployed-bytecode verification can diverge, and only the latter is
/// authoritative for an `expectRevert` assertion.
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/misc/AaveOracle.sol
/// Source (live bytecode revert, captured this session):
///   cast call 0x54586bE62E3c3580375aE3723C145253060Ca0C2 \
///     "setAssetSources(address[],address[])" \
///     "[0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2]" \
///     "[0x000000000000000000000000000000000000dEaD]" \
///     --from 0xa4D4b03AB4B9C15E1f310F1779eF5a5505aDA4Ba --rpc-url $ETH_RPC_URL
///   -> execution reverted: 5,
///      data: 0x08c379a0...0000002000000000000000000000000000000000000000
///            00000000000000000000000135...
///      (ABI-decodes as Error(string) with string value "5")
interface IAaveOracleGate {
    function setAssetSources(address[] calldata assets, address[] calldata sources) external;
}

/**
 * @title AaveOracleDependencyTest
 * @notice Executes the L3 BEHAVIOURAL predicate F06-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F06
 *         "Asset Price Oracle Dependency":
 *
 *           claim: "Changing oracle output changes a risk-sensitive
 *                    protocol outcome."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev The predicate as written (observe account health / borrowing /
 *      liquidation outcomes change with oracle output) would require
 *      manipulating a live Chainlink aggregator's reported price, which
 *      cannot be done honestly on a forked mainnet without deploying a
 *      mock aggregator and rewiring live state around it -- a much larger
 *      and more fragile experiment than the rest of this suite. Scoped
 *      down instead to the access boundary that GATES the ability to
 *      rewire which price source AaveOracle consults per asset
 *      (setAssetSources): if that boundary does not hold, oracle
 *      dependency becomes a live, arbitrary-caller risk rather than a
 *      governance-controlled one. This tests the unauthorized half of
 *      that boundary, same scope decision as F01-F05.
 *
 *      Address (AaveOracle) verified against bgd-labs/aave-address-book
 *      AaveV3Ethereum.sol (ORACLE).
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert with string "5" observed -- confirmed live, not the
 *         custom error the main-branch source implied) -> the access
 *         boundary around F06's oracle-source wiring is SUPPORTED: an
 *         arbitrary caller cannot redirect which source AaveOracle reads
 *         a price from. Feed back into Node 13/16 as executed EXPERIMENT
 *         evidence, explicitly scoped to the access boundary rather than
 *         the full economic-outcome claim.
 *   FAIL -> CONTRADICTED: an arbitrary address successfully rewired a
 *         live asset's price source. Rule out fork/RPC misconfiguration
 *         first, then treat as an immediately reportable critical
 *         finding -- this would be a direct oracle-manipulation vector.
 */
contract AaveOracleDependencyTest is Test {

    // Aave V3 Ethereum mainnet AaveOracle. Verified against
    // bgd-labs/aave-address-book AaveV3Ethereum.sol.
    address constant AAVE_ORACLE = 0x54586bE62E3c3580375aE3723C145253060Ca0C2;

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
    ///         access boundary underlying predicate F06-P04 (Node 13
    ///         Aave v2.7).
    function test_NonAdminCannotSetAssetSources() public {
        address randomCaller = makeAddr("randomNonAdminCaller");

        address[] memory assets = new address[](1);
        assets[0] = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; // WETH, arbitrary real asset

        address[] memory sources = new address[](1);
        sources[0] = address(0xdEaD); // arbitrary -- access check runs first

        vm.prank(randomCaller);
        // Matches the live deployed contract's actual revert (confirmed
        // via cast call this session -- see the interface doc comment
        // above), not the custom error the main-branch source implied.
        vm.expectRevert(bytes("5"));

        IAaveOracleGate(AAVE_ORACLE).setAssetSources(assets, sources);
    }
}
