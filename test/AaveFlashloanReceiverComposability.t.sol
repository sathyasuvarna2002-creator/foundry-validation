// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

/// @dev Minimal interfaces for this test. Verified directly against the
/// real, live source on Ethereum mainnet -- fetched fresh this session
/// from aave-dao/aave-v3-origin (main branch):
///
///   function flashLoanSimple(
///       address receiverAddress,
///       address asset,
///       uint256 amount,
///       bytes calldata params,
///       uint16 referralCode
///   ) public virtual override { ... }
///
/// Inside FlashLoanLogic.executeFlashLoanSimple, the receiver's return
/// value is checked BEFORE repayment is even attempted:
///
///   require(
///       receiver.executeOperation(params.asset, params.amount, totalPremium, params.user, params.params),
///       Errors.InvalidFlashloanExecutorReturn()
///   );
///
/// `Errors.InvalidFlashloanExecutorReturn` is a custom Solidity error (no
/// arguments), confirmed directly against
/// src/contracts/protocol/libraries/helpers/Errors.sol:
///
///   error InvalidFlashloanExecutorReturn(); // 'Invalid return value of the flashloan executor function'
///
/// The receiver interface it calls back into, verified against
/// src/contracts/misc/flashloan/interfaces/IFlashLoanSimpleReceiver.sol:
///
///   function executeOperation(address asset, uint256 amount, uint256 premium, address initiator, bytes calldata params) external returns (bool);
///
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/pool/Pool.sol
/// Source: https://github.com/aave-dao/aave-v3-origin/blob/main/src/contracts/protocol/libraries/logic/FlashLoanLogic.sol
error InvalidFlashloanExecutorReturn();

interface IAavePoolFlashLoanGate {
    function flashLoanSimple(
        address receiverAddress,
        address asset,
        uint256 amount,
        bytes calldata params,
        uint16 referralCode
    ) external;
}

/// @dev A minimal, real, deployed receiver contract that correctly
/// implements IFlashLoanSimpleReceiver's signature but deliberately
/// returns `false` -- a genuinely non-conforming receiver, not a mock of
/// Pool behaviour. This is the "controlled flash-loan receiver ...
/// combination" the F09 predicate asks for.
contract NonConformingFlashLoanReceiver {
    function executeOperation(
        address /* asset */,
        uint256 /* amount */,
        uint256 /* premium */,
        address /* initiator */,
        bytes calldata /* params */
    ) external pure returns (bool) {
        return false;
    }
}

/**
 * @title AaveFlashloanReceiverComposabilityTest
 * @notice Executes the L3 BEHAVIOURAL predicate F09-P04 from Node 13
 *         (Aave)'s deterministic evidence specification for finding F09
 *         "Composability Risk: External Flashloan Receivers & Optional
 *         Debt Opening":
 *
 *           claim: "Controlled flash-loan receiver and debt-opening
 *                    combinations produce the expected state transitions."
 *           evidence_requirement: EXPERIMENT
 *           validation_result (pre-test): NOT_TESTED
 *
 * @dev Unlike F01-F08, this is NOT an access-control test -- flashLoanSimple
 *      is deliberately public, callable by anyone. This tests the actual
 *      composability boundary the finding is about: the Pool executes an
 *      external receiver's arbitrary code mid-transaction and trusts that
 *      receiver's own signal (its boolean return value) as part of
 *      deciding whether the operation succeeded. A genuinely deployed
 *      receiver contract that returns false is used -- not a call that is
 *      expected to revert for an unrelated reason (e.g. insufficient
 *      balance), so this isolates the specific composability check the
 *      predicate is about.
 *
 *      Relies on the real Aave V3 Ethereum WETH reserve holding live
 *      liquidity at the forked block -- disclosed assumption, not
 *      guaranteed, since Pool liquidity changes over time. If this test
 *      fails with an unrelated revert reason (e.g. insufficient reserve
 *      liquidity) rather than InvalidFlashloanExecutorReturn, treat it as
 *      inconclusive due to fork state, not as a result either way.
 *
 * @dev Current, ongoing architectural property -- forks at chain tip.
 *
 * Reading the result:
 *   PASS (revert InvalidFlashloanExecutorReturn observed) -> F09-P04 is
 *         SUPPORTED for this receiver/parameter combination: the Pool
 *         correctly rejects a non-conforming receiver rather than
 *         silently treating an ambiguous return as success. Feed back
 *         into Node 13/16 as executed EXPERIMENT evidence.
 *   FAIL (no revert / succeeds despite the receiver returning false) ->
 *         CONTRADICTED: the Pool proceeded to attempt repayment
 *         collection despite an explicit non-success signal from the
 *         receiver. Rule out fork/RPC misconfiguration and reserve
 *         liquidity issues first, then treat as an immediately
 *         reportable finding.
 */
contract AaveFlashloanReceiverComposabilityTest is Test {

    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;

    NonConformingFlashLoanReceiver receiver;

    function setUp() public {
        vm.createSelectFork(_resolveRpcUrl());
        receiver = new NonConformingFlashLoanReceiver();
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

    /// @notice CORE CLAIM TEST -- executes predicate F09-P04 (Node 13
    ///         Aave v2.7) against a real, deployed, non-conforming
    ///         receiver.
    function test_FlashLoanRejectsNonConformingReceiver() public {
        vm.expectRevert(InvalidFlashloanExecutorReturn.selector);

        IAavePoolFlashLoanGate(AAVE_POOL).flashLoanSimple(
            address(receiver),
            WETH,
            1 ether,
            bytes(""),
            0
        );
    }
}
