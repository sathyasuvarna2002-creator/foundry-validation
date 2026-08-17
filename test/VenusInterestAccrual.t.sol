// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/interfaces/IVToken.sol";

/// @dev Supplementary VToken interface for the two functions this test
/// needs that src/interfaces/IVToken.sol doesn't declare. Both are
/// standard Compound-fork surface (a public accrualBlockNumber state
/// variable auto-generates this getter; accrueInterest() is a public,
/// non-admin-gated maintenance function anyone can call). Kept local
/// rather than added to the shared interface, per the smallest-change
/// principle.
interface IVTokenAccrual {
    function accrualBlockNumber() external view returns (uint256);
    function accrueInterest() external returns (uint256);
}

/// @dev Standard Compound-fork InterestRateModel signature. Confirmed
/// against Node07's own cited evidence: "interestRateModel.getBorrowRate(
/// cashPrior, borrowsPrior, reservesPrior)".
interface IInterestRateModel {
    function getBorrowRate(
        uint256 cash,
        uint256 borrows,
        uint256 reserves
    ) external view returns (uint256);
}

/**
 * @title VenusInterestAccrualTest
 * @notice Validates the claim behind claim_id
 *         VBEP20DELEGATOR-ACCRUEINTEREST-GETBORROWRATE-INTERESTRATEMODEL
 *         (Node07 finding ECONOMIC-DEPENDENCY-01): that accrued
 *         interest (totalBorrows, borrowIndex) is deterministically
 *         driven by the external InterestRateModel's getBorrowRate()
 *         output as blocks advance, per accrueInterest()'s formula:
 *         borrowRateMantissa = interestRateModel.getBorrowRate(cashPrior,
 *         borrowsPrior, reservesPrior); simpleInterestFactor = borrowRate
 *         * blockDelta; interestAccumulated = simpleInterestFactor *
 *         totalBorrowsPrior; totalBorrows/borrowIndex increase
 *         accordingly.
 *
 * @dev Deliberately does NOT attempt to replicate Compound's exact
 *      fixed-point interest math (Exp/mantissa scaling, truncation
 *      behaviour) to assert an exact expected totalBorrows/borrowIndex
 *      value -- doing so risks introducing bugs into the "independent"
 *      verification itself, which would undermine rather than
 *      strengthen the evidence. Instead this test confirms the
 *      dependency's necessary, directly-observable consequence: given
 *      a genuinely non-zero rate from the real InterestRateModel and a
 *      non-zero borrow balance, advancing blocks and calling
 *      accrueInterest() MUST move accrualBlockNumber, totalBorrows, and
 *      borrowIndex upward (Compound's formula is structurally
 *      monotonic-non-decreasing under those conditions) -- a direct,
 *      falsifiable behavioural consequence of the dependency, not just
 *      an assumption that it holds.
 *
 *      Historical-state test (needs a block with active, non-zero
 *      totalBorrows and a live rate) -- pinned to the same
 *      REFERENCE_BLOCK already fully verified in
 *      VenusComptrollerDependency.t.sol, then rolled forward from there.
 *
 * Reading the result:
 *   PASS -> claim SUPPORTED: interest genuinely accrues, driven by the
 *           real InterestRateModel and block progression, as described.
 *   FAIL -> check which assertion failed before concluding CONTRADICTED
 *           -- e.g. a zero borrowRateBefore or zero totalBorrowsBefore
 *           would make "no accrual happened" an UNRESOLVED precondition
 *           failure, not evidence against the claim (see requires below).
 */
contract VenusInterestAccrualTest is Test {

    address constant VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f; // Venus official docs, BNB Chain Mainnet > Core Pool

    // Same reference block already fully verified in
    // VenusComptrollerDependency.t.sol (real, non-zero supply cap and
    // market activity confirmed there) -- reused here rather than
    // guessing a new block, then rolled forward to observe accrual.
    uint256 constant REFERENCE_BLOCK = 84688236;

    // Rolled forward far enough that interest accrual is measurable
    // without relying on sub-wei precision -- comfortably short of
    // REFERENCE_BLOCK + this delta reaching the real attack block
    // (86731941, confirmed via cast tx), so this stays within the same
    // pre-patch historical window throughout.
    uint256 constant BLOCKS_FORWARD = 200_000;

    function setUp() public {

        require(VTHE != address(0), "VTHE not set");

        vm.createSelectFork(vm.envString("BSC_RPC_URL"), REFERENCE_BLOCK);
    }

    /// @notice CORE CLAIM TEST -- maps to claim_id
    ///         VBEP20DELEGATOR-ACCRUEINTEREST-GETBORROWRATE-INTERESTRATEMODEL
    function test_InterestAccrualDrivenByRateModelAndBlocks() public {

        IVToken vToken = IVToken(VTHE);
        IVTokenAccrual vTokenAccrual = IVTokenAccrual(VTHE);

        uint256 cashBefore = vToken.getCash();
        uint256 totalBorrowsBefore = vToken.totalBorrows();
        uint256 totalReservesBefore = vToken.totalReserves();
        uint256 borrowIndexBefore = vToken.borrowIndex();
        uint256 accrualBlockBefore = vTokenAccrual.accrualBlockNumber();

        require(totalBorrowsBefore > 0, "totalBorrows is 0 at this block -- no interest can accrue regardless of rate, cannot test this claim meaningfully here");

        address interestRateModelAddr = vToken.interestRateModel();
        require(interestRateModelAddr != address(0), "interestRateModel not set at this block");

        uint256 borrowRateBefore = IInterestRateModel(interestRateModelAddr).getBorrowRate(
            cashBefore,
            totalBorrowsBefore,
            totalReservesBefore
        );

        require(borrowRateBefore > 0, "InterestRateModel returned a 0 borrow rate at this block -- no interest would accrue regardless of blocks passed, cannot test this claim meaningfully here");

        // ---- Advance blocks and let interest accrue ----
        vm.roll(block.number + BLOCKS_FORWARD);

        vTokenAccrual.accrueInterest();

        uint256 totalBorrowsAfter = vToken.totalBorrows();
        uint256 borrowIndexAfter = vToken.borrowIndex();
        uint256 accrualBlockAfter = vTokenAccrual.accrualBlockNumber();

        // ---- 1. Confirm accrual actually ran and advanced its own bookkeeping ----
        assertGt(
            accrualBlockAfter,
            accrualBlockBefore,
            "accrualBlockNumber did not advance -- accrueInterest() may not have executed as expected"
        );

        // ---- 2. THE CORE CLAIM: borrow index moved (interest compounded) ----
        assertGt(
            borrowIndexAfter,
            borrowIndexBefore,
            "borrowIndex did not increase despite a non-zero borrow rate and non-zero borrows over 200,000 blocks -- claim NOT supported at this block, or accrueInterest() is not wired to the InterestRateModel the way Node06 described"
        );

        // ---- 3. THE CORE CLAIM: total borrows grew from accrued interest ----
        assertGt(
            totalBorrowsAfter,
            totalBorrowsBefore,
            "totalBorrows did not increase despite a non-zero borrow rate and existing borrows over 200,000 blocks -- claim NOT supported at this block"
        );

        console2.log("borrowRateBefore (per block, mantissa)", borrowRateBefore);
        console2.log("totalBorrowsBefore", totalBorrowsBefore);
        console2.log("totalBorrowsAfter", totalBorrowsAfter);
        console2.log("totalBorrowsDelta", totalBorrowsAfter - totalBorrowsBefore);
        console2.log("borrowIndexBefore", borrowIndexBefore);
        console2.log("borrowIndexAfter", borrowIndexAfter);
    }
}
