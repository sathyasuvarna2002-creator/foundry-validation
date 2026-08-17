// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./BaseValidator.sol";
import "../interfaces/IVToken.sol";
import "../interfaces/IComptroller.sol";
import "../models/ValidationResult.sol";

contract VenusValidator is BaseValidator {

    function protocolName()
        external
        pure
        override
        returns (string memory)
    {
        return "Venus Protocol";
    }

    function expectedChainId()
        external
        pure
        override
        returns (uint256)
    {
        return 56;
    }

    function validate(
        address vTokenAddress
    )
        external
        view
        override
        returns (ValidationResult memory)
    {
        ValidationResult memory result;

        initialiseResult(
            result,
            "Venus Protocol",
            vTokenAddress
        );

        if (!result.contractExists) {
            return result;
        }

        result.runtimeValidationExecuted = true;
        uint256 checksPerformed = 0;
        uint256 checksPassed = 0;

        // =====================================================
        // Underlying Asset
        // =====================================================

        try IVToken(vTokenAddress).underlying()
        returns (address underlying)
        {
            checksPerformed++;

            result.underlyingAssetExists =
                isValidAddress(underlying);

            result.underlyingAsset =
                underlying;

            if (result.underlyingAssetExists) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Exchange Rate
        // =====================================================

        try IVToken(vTokenAddress).exchangeRateStored()
        returns (uint256 exchangeRate)
        {
            checksPerformed++;

            result.exchangeRateAvailable = true;
            result.exchangeRate = exchangeRate;

            if (result.exchangeRateAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Interest Rate Model
        // =====================================================

        try IVToken(vTokenAddress).interestRateModel()
        returns (address irm)
        {
            checksPerformed++;

            result.interestRateModelExists =
                isValidAddress(irm);

            result.interestRateModel = irm;

            if (result.interestRateModelExists) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Comptroller
        // =====================================================

        try IVToken(vTokenAddress).comptroller()
        returns (address comptroller)
        {
            checksPerformed++;

            result.comptrollerExists =
                isValidAddress(comptroller);

            result.comptroller =
                comptroller;

            if (result.comptrollerExists) {
                checksPassed++;
            }

            if (result.comptrollerExists) {

                try IComptroller(comptroller)
                    .getAllMarkets()
                returns (address[] memory markets)
                {
                    checksPerformed++;

                    result.listedMarkets =
                        markets.length;

                    // Backwards compatibility -- also treat a
                    // populated market list as evidence of a
                    // functioning reserve/market registry, matching
                    // AaveValidator's reserveRegistryExists pattern.
                    result.reserveRegistryExists =
                        markets.length > 0;

                    result.reserveCount =
                        markets.length;

                    if (markets.length > 0) {
                        checksPassed++;
                    }
                }
                catch {}
            }
        }
        catch {}

        // =====================================================
        // Borrow Index
        // =====================================================

        try IVToken(vTokenAddress).borrowIndex()
        returns (uint256 borrowIndex)
        {
            checksPerformed++;

            result.borrowIndexAvailable = true;
            result.borrowIndex = borrowIndex;

            if (result.borrowIndexAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Cash
        // =====================================================

        try IVToken(vTokenAddress).getCash()
        returns (uint256 cash)
        {
            checksPerformed++;

            result.cashAvailable = true;
            result.cash = cash;

            if (result.cashAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Total Borrows
        // =====================================================

        try IVToken(vTokenAddress).totalBorrows()
        returns (uint256 totalBorrows)
        {
            checksPerformed++;

            result.totalBorrowsAvailable = true;
            result.totalBorrows = totalBorrows;

            if (result.totalBorrowsAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Total Reserves
        // =====================================================

        try IVToken(vTokenAddress).totalReserves()
        returns (uint256 totalReserves)
        {
            checksPerformed++;

            result.totalReservesAvailable = true;
            result.totalReserves = totalReserves;

            if (result.totalReservesAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // Reserve Factor
        // =====================================================

        try IVToken(vTokenAddress)
            .reserveFactorMantissa()
        returns (uint256 reserveFactor)
        {
            checksPerformed++;

            result.reserveFactorAvailable = true;
            result.reserveFactorMantissa =
                reserveFactor;

            if (result.reserveFactorAvailable) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // RUNTIME VALIDATION SUMMARY
        // =====================================================
        //
        // Mirrors AaveValidator's convention exactly: checksPerformed
        // counts calls that succeeded (returned without reverting),
        // checksPassed counts those whose returned value also met a
        // basic validity condition (non-zero address, or simply
        // "available" for numeric values with no invalid-but-nonreverting
        // case). Previously this whole block was missing from
        // VenusValidator -- these five fields silently stayed at their
        // Solidity zero-defaults (false/0) regardless of how many of
        // the try/catch checks above actually succeeded, which is why
        // Venus's /validate output showed runtimeChecksPerformed: 0 and
        // runtimeValidationExecuted: false even when individual fields
        // like comptrollerExists/exchangeRateAvailable were correctly
        // populated.

        result.runtimeChecksPerformed = checksPerformed;
        result.runtimeChecksPassed = checksPassed;

        result.architecturalEvidenceCount = checksPassed;

        result.runtimeValidationPassed =
            checksPerformed > 0 &&
            ((checksPassed * 100) / checksPerformed >= 80);

        result.validatedAt = block.timestamp;

        return result;
    }
}
