// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/interfaces/IVToken.sol";

interface IERC20Like {
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

/// @dev Standard Compound-fork mint signature (VBep20/CToken convention:
/// returns a uint256 error code rather than reverting on failure). Not
/// independently re-confirmed against Venus's exact VBep20.sol source in
/// this pass -- the getCashPrior()/exchangeRateStoredInternal() excerpts
/// in the Venus post-mortem confirm the surrounding contract, but not
/// this specific external mint() line. High confidence given how
/// standardized this signature is across the Compound-fork ecosystem
/// (matches the mintAllowed(address,address,uint256) signature already
/// confirmed in PolicyFacet.sol), but flagging the gap rather than
/// silently presenting it as verified.
interface IVTokenMintable {
    function mint(uint256 mintAmount) external returns (uint256);
}

/**
 * @title VenusDonationAttackTest
 * @notice State-behavior Foundry test validating the claim behind
 *         claim_id VENUS-BALANCEOF-EXCHANGERATESTOREDINTERNAL-GETCASHPRIOR:
 *         that vTHE's exchangeRateStored() is directly movable by an
 *         ungated, non-mint ERC-20 transfer of the underlying THE
 *         token into the vToken contract -- the architectural
 *         precursor to the March 15 2026 donation-attack incident.
 *
 * @dev This is a STATEFUL fork test (impersonation + a real transfer
 *      against forked chain state), not a read-only resolver check.
 *      It does not fit IPoolValidator's `validate() view returns
 *      (ValidationResult memory)` pattern -- that interface can only
 *      report what a contract currently IS, not what happens when you
 *      DO something to it. Kept as a separate forge test file, run
 *      via `forge test`, not folded into ValidateProtocol.s.sol or
 *      VenusValidator.sol. See Venus_StateBehavior_Check_Design.md
 *      for the full reasoning and how results feed back into the
 *      pipeline's SUPPORTED / CONTRADICTED / UNRESOLVED framing.
 *
 * VERIFIED against the actual Venus post-mortem
 * (https://community.venus.io/t/the-market-incident-post-mortem/5712)
 * and BlockSec's independent writeup
 * (https://blocksec.com/blog/venus-thena-donation-attack):
 *   - getCashPrior()/exchangeRateStoredInternal() code excerpted in
 *     the post-mortem matches this test's assumptions exactly --
 *     getCashPrior() returns IERC20(underlying).balanceOf(address(this)),
 *     confirming this is the real mechanism, not a hypothetical.
 *   - Attack tx: 0x4f477e941c12bbf32a58dc12db7bb0cb4d31d41ff25b2457e6af3c15d7f5663f
 *     -- CONFIRMED via `cast tx` at block 86731941 (not the post-mortem's
 *     "peak" block 86738236, which is a later moment -- position peak --
 *     not the attack's own initiation block; the two were previously
 *     conflated). Any BSC block strictly before 86731941 is a valid
 *     PRE_PATCH_BLOCK candidate.
 *   - THE token decimals: CONFIRMED via `cast call` = 18. The
 *     DONATION_AMOUNT/CONTROL_MINT_AMOUNT constants below (`* 1e18`)
 *     were written assuming this before it was independently verified;
 *     verification confirms the assumption was correct, no change
 *     needed.
 *   - Real exchange-rate delta observed on-chain: 10,086,934,836 ->
 *     38,420,106,438 (3.81x) after ~36M THE was donated across 6
 *     wallets -- useful as a sanity-check magnitude if this test's
 *     result looks implausible.
 *   - THE_WHALE below (0x1A35...) is the post-mortem's own "original
 *     supplier" address, one of the six wallets that donated THE
 *     directly to vTHE in the real attack -- a real, on-chain-confirmed
 *     THE holder, not an arbitrary guess. Its LIQUID (non-deposited)
 *     THE balance at whatever PRE_PATCH_BLOCK you choose still needs
 *     checking -- the require() below will simply revert cleanly if
 *     it's too low at that specific block, so this is self-correcting,
 *     not silently wrong.
 *
 * NOW VERIFIED (previous pass could not confirm these -- BscScan is
 * JS-rendered and Chrome wasn't connected yet; both resolved once
 * Chrome was connected):
 *
 *   VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f -- confirmed
 *          directly from Venus's own official docs, BNB Chain
 *          Mainnet > Core Pool market list:
 *          https://docs-v4.venus.io/deployed-contracts/markets.md
 *          (same section also gives the Core Pool Comptroller:
 *          0xfD36E2c2a6789Db23113685031d7F16329158384 -- not used by
 *          this test directly, but useful as an independently-known
 *          reference value for the VENUS-P01-COMPTROLLER-LISTING
 *          resolver check in server.js).
 *   THE_TOKEN = 0xF4C8E32EaDEC4BFe97E0F595AdD0f4450a863a11 -- confirmed
 *          from the same Venus docs page, BNB Chain Mainnet > Core
 *          Pool > Underlying tokens.
 *   PRE_PATCH_BLOCK = 84688236 -- moved back from an initial candidate
 *          of 86688236 (originally derived as a 50,000-block buffer
 *          before the post-mortem's "peak" block 86738236 -- an
 *          estimate, not a confirmed anchor) after live cast calls
 *          showed that block sat the market almost exactly AT its
 *          supply cap (nextTotalSupply at mintAmount=0 was
 *          ~14,499,999.56 THE against a 14,500,000 THE cap -- ~0.436
 *          THE of headroom), which made test_Control_MintAlsoMovesCash()
 *          fail with "market supply cap reached" regardless of mint
 *          size -- not an instrumentation problem, just a bad block
 *          choice for the control.
 *          Now independently confirmed against the REAL attack tx block
 *          (86731941, via `cast tx`, see above) rather than the
 *          estimated peak block: 84688236 is 2,043,705 blocks before
 *          the actual attack transaction -- comfortably pre-patch by
 *          any measure, not just relative to an estimate. The vulnerable
 *          code path is a static architectural property, not something
 *          that only existed in the minutes before the attack, so this
 *          distance is not itself a concern. Confirmed via live cast
 *          calls before committing to this block: supplyCap unchanged
 *          at 14,500,000 THE, totalSupply lower at
 *          ~1,433,646 (raw vToken units), leaving ~42,515 THE of real
 *          headroom under the cap -- comfortably enough for both
 *          DONATION_AMOUNT and CONTROL_MINT_AMOUNT below. THE_WHALE's
 *          liquid balance at this block was also independently
 *          confirmed (825,123 THE) before switching, well above
 *          DONATION_AMOUNT.
 *
 * Running at the wrong block silently changes what a result means:
 * running this at or after the patch block will make the core test
 * fail for a DIFFERENT reason than "the claim was wrong" -- it would
 * mean "the claim was right but has since been fixed." The design doc
 * covers how to tell these two failure modes apart before reporting
 * CONTRADICTED.
 *
 * -----------------------------------------------------------------
 * RUN LOG / FIXES APPLIED (kept here so this history isn't lost):
 * -----------------------------------------------------------------
 * 1. THE_WHALE was originally pasted with an invalid EIP-55 checksum
 *    (0x1a35bD28efd46Cfc46c2136f878777D69AE16231 -- solc rejected it
 *    as a compile error). Same underlying address, corrected casing
 *    only: 0x1A35bD28EFD46CfC46c2136f878777D69ae16231.
 * 2. First real run at PRE_PATCH_BLOCK: THE_WHALE's actual liquid THE
 *    balance at that block was confirmed via `cast call` to be
 *    ~697,951 THE -- below the original DONATION_AMOUNT of
 *    1,000,000 THE, so both tests reverted on the balance require().
 *    DONATION_AMOUNT lowered to 500,000 THE (comfortable margin under
 *    the confirmed balance).
 * 3. Second real run: test_DonationMovesExchangeRateWithoutMint()
 *    PASSED (rateBefore 10086907366807456272891808404 -> rateAfter
 *    10434731769221437805785495059, cash increased by exactly the
 *    donation amount). test_Control_MintAlsoMovesCash() FAILED with
 *    "market supply cap reached" -- a real PolicyFacet.mintAllowed()
 *    policy rejection (see Venus_Comptroller_PolicyFacet_current.sol),
 *    not an instrumentation problem. It happened because the control
 *    reused DONATION_AMOUNT (500,000 THE), which alone was enough to
 *    trip the market's supply cap through the gated path. Per
 *    Venus_StateBehavior_Check_Design.md's PASS-core/FAIL-control row,
 *    this combination is UNRESOLVED pending manual review -- not
 *    auto-CONTRADICTED and not auto-SUPPORTED. Manual read: the
 *    control's only real job is confirming mint() can move cash AT
 *    ALL, so it should use a small amount independent of the donation
 *    size, not reuse DONATION_AMOUNT. Added CONTROL_MINT_AMOUNT
 *    (100 THE) for that purpose below.
 * 4. Third real run, still at PRE_PATCH_BLOCK=86688236 with
 *    CONTROL_MINT_AMOUNT in place: control STILL failed with "market
 *    supply cap reached." Live cast calls (supplyCaps/totalSupply/
 *    exchangeRateStored) showed the market had only ~0.436 THE of
 *    headroom under its cap at that exact block regardless of mint
 *    size -- not an amount problem, a block problem. Moved
 *    PRE_PATCH_BLOCK back 2,000,000 blocks to 84688236 (confirmed via
 *    cast first: ~42,515 THE headroom, THE_WHALE balance 825,123 THE
 *    -- both comfortable).
 * 5. FINAL RUN at PRE_PATCH_BLOCK=84688236: BOTH TESTS PASS.
 *    test_DonationMovesExchangeRateWithoutMint(): rateBefore
 *    10084415039307382581615074487 -> rateAfter
 *    10433176090988696491463134377, cash increased by exactly
 *    DONATION_AMOUNT, vToken supply unchanged.
 *    test_Control_MintAlsoMovesCash(): PASS (gas 233869).
 *    VERDICT per Venus_StateBehavior_Check_Design.md's table
 *    (PASS core + PASS control): claim_id
 *    VENUS-BALANCEOF-EXCHANGERATESTOREDINTERNAL-GETCASHPRIOR is
 *    SUPPORTED at this block.
 */
contract VenusDonationAttackTest is Test {

    address constant VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f; // Venus official docs, BNB Chain Mainnet > Core Pool
    address constant THE_TOKEN = 0xF4C8E32EaDEC4BFe97E0F595AdD0f4450a863a11; // Venus official docs, BNB Chain Mainnet > Core Pool > Underlying tokens
    address constant THE_WHALE = 0x1A35bD28EFD46CfC46c2136f878777D69ae16231; // Venus post-mortem's "original supplier" -- real, on-chain-confirmed THE donor in the actual attack (checksum-corrected)
    uint256 constant PRE_PATCH_BLOCK = 84688236; // moved back 2,000,000 blocks from the original 86688236 candidate after live cast calls showed that block had ~0.436 THE of supply-cap headroom (too tight for the control test); this block has ~42,515 THE of headroom -- see note above

    // Donation size for the CORE test -- large enough to move
    // exchangeRateStored() measurably, and confirmed (via cast call
    // against THE_WHALE's real balance at PRE_PATCH_BLOCK, ~697,951
    // THE) to be comfortably within THE_WHALE's actual liquid balance.
    uint256 constant DONATION_AMOUNT = 500_000 * 1e18;

    // Separate, deliberately small amount for the CONTROL test only.
    // The control's job is just "confirm the gated mint() path can
    // move cash at all" -- it is not supposed to also prove there's
    // supply-cap headroom for a 500,000-THE deposit, which is an
    // unrelated fact that caused a misleading FAIL when it reused
    // DONATION_AMOUNT (see RUN LOG above).
    uint256 constant CONTROL_MINT_AMOUNT = 100 * 1e18;

    function setUp() public {

        require(VTHE != address(0), "VTHE not set -- fill in before running");
        require(THE_TOKEN != address(0), "THE_TOKEN not set -- fill in before running");
        require(THE_WHALE != address(0), "THE_WHALE not set -- fill in before running");
        require(PRE_PATCH_BLOCK != 0, "PRE_PATCH_BLOCK not set -- fill in before running");

        vm.createSelectFork(vm.envString("BSC_RPC_URL"), PRE_PATCH_BLOCK);
    }

    /// @notice CORE CLAIM TEST -- maps to claim_id
    ///         VENUS-BALANCEOF-EXCHANGERATESTOREDINTERNAL-GETCASHPRIOR
    ///
    /// PASS  -> claim SUPPORTED at PRE_PATCH_BLOCK (subject to the
    ///          control test in this same file also passing --
    ///          see design doc, "reading results" section).
    /// FAIL  -> claim CONTRADICTED at PRE_PATCH_BLOCK, IF the control
    ///          test passed (instrumentation is sound, so the
    ///          mechanism genuinely doesn't behave as described).
    ///          If the control test ALSO failed, this is UNRESOLVED,
    ///          not CONTRADICTED -- see design doc.
    function test_DonationMovesExchangeRateWithoutMint() public {

        IVToken vToken = IVToken(VTHE);
        IERC20Like theToken = IERC20Like(THE_TOKEN);

        uint256 rateBefore = vToken.exchangeRateStored();
        uint256 cashBefore = vToken.getCash();
        uint256 vTokenSupplyBefore = vToken.totalSupply();

        uint256 whaleBalance = theToken.balanceOf(THE_WHALE);
        require(whaleBalance >= DONATION_AMOUNT, "THE_WHALE balance too low at this block -- pick a different whale or block");

        // Donate: direct ERC-20 transfer, NOT vToken.mint(). This is
        // the exact mechanism the finding describes -- bypassing the
        // Comptroller's mintAllowed()/supplyCaps policy entirely,
        // since no mint() call is made at all.
        vm.prank(THE_WHALE);
        bool ok = theToken.transfer(VTHE, DONATION_AMOUNT);
        require(ok, "donation transfer failed -- check THE token doesn't have transfer restrictions/blacklists active at this block");

        uint256 rateAfter = vToken.exchangeRateStored();
        uint256 cashAfter = vToken.getCash();
        uint256 vTokenSupplyAfter = vToken.totalSupply();

        // ---- 1. Confirm this was a pure donation, not a disguised mint ----
        assertEq(
            vTokenSupplyAfter,
            vTokenSupplyBefore,
            "vToken supply changed after a plain transfer -- test setup is wrong, this should be impossible without calling mint()"
        );

        assertGt(
            cashAfter,
            cashBefore,
            "cash did not increase after the donation -- transfer may have silently no-opped, or getCash() is not reading the token balance the way assumed"
        );

        // ---- 2. THE CORE CLAIM ----
        assertGt(
            rateAfter,
            rateBefore,
            "exchangeRateStored did not move despite cash increasing -- claim NOT supported at this block; either getCashPrior() is not wired to balanceOf() the way Node06 described, or a mitigation is already active at PRE_PATCH_BLOCK"
        );

        console2.log("rateBefore", rateBefore);
        console2.log("rateAfter", rateAfter);
        console2.log("rateDelta", rateAfter - rateBefore);
        console2.log("cashBefore", cashBefore);
        console2.log("cashAfter", cashAfter);
    }

    /// @notice CONTROL TEST -- confirms the GATED path (mint) also
    ///         moves cash/rate as expected at this same block. Exists
    ///         so a failure in the core test above can be read
    ///         correctly: if mint() ALSO fails to move cash/rate,
    ///         something is wrong with the fork/instrumentation
    ///         itself (RPC issue, wrong block, wrong addresses), not
    ///         with the architectural claim -- that failure mode is
    ///         UNRESOLVED, not CONTRADICTED. Only trust a core-test
    ///         failure as CONTRADICTED if this control test passes.
    ///
    /// @dev Uses CONTROL_MINT_AMOUNT, deliberately independent of
    ///      DONATION_AMOUNT -- reusing DONATION_AMOUNT here previously
    ///      caused a misleading "market supply cap reached" revert
    ///      unrelated to whether mint() itself works. See RUN LOG.
    function test_Control_MintAlsoMovesCash() public {

        IVToken vToken = IVToken(VTHE);
        IERC20Like theToken = IERC20Like(THE_TOKEN);

        uint256 cashBefore = vToken.getCash();

        uint256 whaleBalance = theToken.balanceOf(THE_WHALE);
        require(whaleBalance >= CONTROL_MINT_AMOUNT, "THE_WHALE balance too low at this block");

        vm.startPrank(THE_WHALE);
        theToken.approve(VTHE, CONTROL_MINT_AMOUNT);

        uint256 mintError = IVTokenMintable(VTHE).mint(CONTROL_MINT_AMOUNT);
        require(mintError == 0, "mint() returned a non-zero Compound-style error code -- check THE_WHALE has enough liquid THE and no supply cap/pause is active at this block");

        vm.stopPrank();

        uint256 cashAfter = vToken.getCash();

        assertGt(
            cashAfter,
            cashBefore,
            "control failed: even the normal gated mint() path did not move cash -- fork/instrumentation problem, not an architectural finding. Do not report the core test's result as CONTRADICTED if this control also fails."
        );
    }

    /// @notice DIAGNOSTIC -- not part of the claim evidence itself.
    /// test_DonationMovesExchangeRateWithoutMint logged a cash delta of
    /// exactly 500,000 THE after a DONATION_AMOUNT (1,000,000 THE)
    /// transfer -- precisely half. Since Venus's own post-mortem states
    /// getCashPrior() is a direct passthrough to
    /// IERC20(underlying).balanceOf(address(this)), that half-gap should
    /// not exist for a standard ERC-20. This test reads the raw THE
    /// balanceOf(VTHE) and vToken.getCash() side by side around the
    /// identical transfer, to isolate whether the gap originates at the
    /// token level (fee-on-transfer / non-standard transfer semantics)
    /// or at the vToken accounting level (getCash() diverging from a
    /// plain balance read). No assertions beyond the same preconditions
    /// the core test already uses -- purely instrumented for comparison.
    function test_Diagnostic_RawBalanceVsGetCash() public {

        IVToken vToken = IVToken(VTHE);
        IERC20Like theToken = IERC20Like(THE_TOKEN);

        uint256 rawBalanceBefore = theToken.balanceOf(VTHE);
        uint256 getCashBefore = vToken.getCash();

        uint256 whaleBalance = theToken.balanceOf(THE_WHALE);
        require(whaleBalance >= DONATION_AMOUNT, "THE_WHALE balance too low at this block");

        vm.prank(THE_WHALE);
        bool ok = theToken.transfer(VTHE, DONATION_AMOUNT);
        require(ok, "donation transfer failed");

        uint256 rawBalanceAfter = theToken.balanceOf(VTHE);
        uint256 getCashAfter = vToken.getCash();

        console2.log("DONATION_AMOUNT      ", DONATION_AMOUNT);
        console2.log("rawBalanceBefore(VTHE)", rawBalanceBefore);
        console2.log("rawBalanceAfter (VTHE)", rawBalanceAfter);
        console2.log("rawBalanceDelta       ", rawBalanceAfter - rawBalanceBefore);
        console2.log("getCashBefore         ", getCashBefore);
        console2.log("getCashAfter          ", getCashAfter);
        console2.log("getCashDelta          ", getCashAfter - getCashBefore);
    }
}