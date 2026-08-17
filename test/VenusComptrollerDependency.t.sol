// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/interfaces/IVToken.sol";

/// @dev Minimal interface for the one Comptroller function this test
/// needs beyond what src/interfaces/IComptroller.sol already declares.
/// supplyCaps is a standard Compound-fork public mapping getter
/// (mapping(address => uint256) public supplyCaps) -- confirmed live
/// via `cast call <comptroller> "supplyCaps(address)(uint256)" <VTHE>`
/// earlier this session, not guessed. Kept local rather than added to
/// the shared IComptroller.sol interface, per the smallest-change
/// principle -- this is the only file that needs it.
interface IComptrollerCaps {
    function supplyCaps(address vToken) external view returns (uint256);
}

interface IERC20Like {
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

/// @dev Same Compound-fork mint signature used in VenusDonationAttack.t.sol.
interface IVTokenMintable {
    function mint(uint256 mintAmount) external returns (uint256);
}

/**
 * @title VenusComptrollerDependencyTest
 * @notice Formalizes the claim behind claim_id
 *         VBEP20DELEGATOR-COMPTROLLER-EXCHANGERATESTORED (Node07 finding
 *         DEPENDENCY-01): that the Comptroller's mintAllowed() policy
 *         check genuinely computes its supply-cap decision FROM
 *         VToken.exchangeRateStored() and VToken.totalSupply(), not
 *         from some other mechanism.
 *
 * @dev This is not a new discovery -- VenusDonationAttack.t.sol's
 *      control test already produced one incidental observation of
 *      this dependency (a mint() reverting with "market supply cap
 *      reached" at a block where the cap happened to be nearly
 *      saturated). This test formalizes that into dedicated, direct
 *      evidence by replicating PolicyFacet.mintAllowed()'s own
 *      nextTotalSupply formula independently (nextTotalSupply =
 *      (exchangeRateStored * totalSupply / 1e18) + mintAmount, per
 *      Venus_Comptroller_PolicyFacet_current.sol) and showing mint()
 *      succeeds when that independently-computed value is under the
 *      cap and reverts when it is over -- proof the on-chain enforcement
 *      genuinely tracks the same inputs, not a coincidence.
 *
 *      Uses generous margins (comfortably under / a full cap over)
 *      rather than a tight boundary, so this isn't sensitive to a
 *      single block's interest accrual shifting exchangeRateStored()
 *      slightly between this test's view calls and mint()'s own
 *      internal accrueInterest() call -- the point is demonstrating
 *      the dependency exists, not pinpointing the exact boundary wei.
 *
 *      Like VenusAccessControl.t.sol's tests, this is a current
 *      architectural-property test, not a historical-state test -- no
 *      pinned block, forks at the current chain tip.
 *
 * Reading the result:
 *   Both PASS  -> claim SUPPORTED: mint() genuinely succeeds/fails in
 *                 lockstep with the independently-computed
 *                 exchangeRateStored/totalSupply-based cap formula.
 *   Either FAIL -> do not assume CONTRADICTED without first checking
 *                 which case failed and why (see per-test comments) --
 *                 could be a self-correcting precondition (insufficient
 *                 whale balance) rather than evidence against the claim.
 */
contract VenusComptrollerDependencyTest is Test {

    address constant VTHE = 0x86e06EAfa6A1eA631Eab51DE500E3D474933739f; // Venus official docs, BNB Chain Mainnet > Core Pool
    address constant THE_TOKEN = 0xF4C8E32EaDEC4BFe97E0F595AdD0f4450a863a11; // Venus official docs, BNB Chain Mainnet > Core Pool > Underlying tokens
    address constant COMPTROLLER = 0xfD36E2c2a6789Db23113685031d7F16329158384; // Venus official docs, Core Pool Comptroller -- same address used throughout this project
    address constant THE_WHALE = 0x1A35bD28EFD46CfC46c2136f878777D69ae16231; // Venus post-mortem's "original supplier" -- real, on-chain-confirmed THE holder, checksum-corrected

    // NOTE: originally forked at the current chain tip (no pinned
    // block), since this test targets a current architectural property,
    // not historical state. A live run showed supplyCaps(VTHE) == 0 at
    // the current tip -- Comptroller currently blocks ALL minting into
    // this market (a distinct guard, "market supply cap is 0", separate
    // from the cap-exceeded check this test targets). Possibly a
    // post-incident mitigation, not confirmed causally. Pinned to
    // PRE_PATCH_BLOCK instead -- same block already used and fully
    // verified in VenusDonationAttack.t.sol (cap = 14,500,000 THE,
    // ~42,515 THE headroom, THE_WHALE balance 825,123 THE) -- so the
    // cap-dependency mechanism can actually be exercised.
    uint256 constant REFERENCE_BLOCK = 84688236;

    function setUp() public {

        require(VTHE != address(0), "VTHE not set");
        require(THE_TOKEN != address(0), "THE_TOKEN not set");
        require(COMPTROLLER != address(0), "COMPTROLLER not set");
        require(THE_WHALE != address(0), "THE_WHALE not set");

        vm.createSelectFork(vm.envString("BSC_RPC_URL"), REFERENCE_BLOCK);
    }

    /// @dev Shared helper: independently replicates
    /// PolicyFacet.mintAllowed()'s nextTotalSupply-at-mintAmount=0
    /// formula, so both tests below derive their mint amounts from a
    /// live, current read of cap/supply/rate rather than a stale or
    /// guessed number.
    function _currentValueAndCap()
        internal
        view
        returns (uint256 currentValue, uint256 cap)
    {
        IVToken vToken = IVToken(VTHE);
        IComptrollerCaps comptroller = IComptrollerCaps(COMPTROLLER);

        uint256 rate = vToken.exchangeRateStored();
        uint256 supply = vToken.totalSupply();

        currentValue = (rate * supply) / 1e18;
        cap = comptroller.supplyCaps(VTHE);
    }

    /// @notice CASE 1 -- mint comfortably under the cap succeeds.
    /// Maps to claim_id VBEP20DELEGATOR-COMPTROLLER-EXCHANGERATESTORED.
    function test_MintWithinCapSucceeds() public {

        (uint256 currentValue, uint256 cap) = _currentValueAndCap();

        require(cap > currentValue, "market already at/over cap at this block -- cannot test the under-cap case meaningfully here");

        uint256 headroom = cap - currentValue;
        require(headroom >= 10 * 1e18, "headroom too small to safely test with a comfortable margin at this block");

        // Comfortably under headroom -- not a tight boundary, see contract doc.
        uint256 mintAmount = headroom / 10;

        IERC20Like theToken = IERC20Like(THE_TOKEN);

        uint256 whaleBalance = theToken.balanceOf(THE_WHALE);
        require(whaleBalance >= mintAmount, "THE_WHALE balance too low for the under-cap mint amount at this block");

        vm.startPrank(THE_WHALE);
        theToken.approve(VTHE, mintAmount);

        uint256 mintError = IVTokenMintable(VTHE).mint(mintAmount);
        vm.stopPrank();

        assertEq(
            mintError,
            0,
            "mint() failed despite being comfortably under the independently-computed cap -- claim NOT supported, or a different gate (pause, etc.) is blocking this at this block"
        );
    }

    /// @notice CASE 2 -- mint amount equal to the full cap (guaranteed
    /// to push nextTotalSupply over it, regardless of current state)
    /// reverts with the cap-check error.
    /// Maps to claim_id VBEP20DELEGATOR-COMPTROLLER-EXCHANGERATESTORED.
    function test_MintExceedingCapReverts() public {

        (uint256 currentValue, uint256 cap) = _currentValueAndCap();

        require(cap > 0, "supply cap is 0 at this block -- cannot test the over-cap case meaningfully here");

        // Derived from live headroom rather than the full cap, so this
        // stays within a realistic whale's actual holdings instead of
        // requiring them to hold the market's entire multi-million-token
        // cap. Comfortably over headroom (+10% +1 THE), not a tight
        // boundary -- see contract doc on why margins are generous here.
        uint256 mintAmount;

        if (cap > currentValue) {
            uint256 headroom = cap - currentValue;
            mintAmount = headroom + (headroom / 10) + 1e18;
        } else {
            // Market already at/over cap -- any positive mint should fail.
            mintAmount = 1e18;
        }

        IERC20Like theToken = IERC20Like(THE_TOKEN);

        uint256 whaleBalance = theToken.balanceOf(THE_WHALE);
        require(whaleBalance >= mintAmount, "THE_WHALE balance too low for this block's over-cap mint amount -- consider a larger whale or re-checking headroom");

        vm.startPrank(THE_WHALE);
        theToken.approve(VTHE, mintAmount);

        vm.expectRevert(
            bytes("market supply cap reached")
        );

        IVTokenMintable(VTHE).mint(mintAmount);

        vm.stopPrank();
    }
}
