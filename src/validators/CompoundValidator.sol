// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./BaseValidator.sol";
import "../models/ValidationResult.sol";

interface ICToken {

    function underlying()
        external
        view
        returns (address);

    function comptroller()
        external
        view
        returns (address);

    function interestRateModel()
        external
        view
        returns (address);

    function exchangeRateStored()
        external
        view
        returns (uint256);

    function borrowIndex()
        external
        view
        returns (uint256);

    function totalBorrows()
        external
        view
        returns (uint256);

    function totalReserves()
        external
        view
        returns (uint256);

    function reserveFactorMantissa()
        external
        view
        returns (uint256);

    function getCash()
        external
        view
        returns (uint256);

}

interface ICompoundComptroller {

    function getAllMarkets()
        external
        view
        returns (address[] memory);

}

contract CompoundValidator is BaseValidator {

    function protocolName()
        external
        pure
        override
        returns (string memory)
    {
        return "Compound";
    }

    function expectedChainId()
        external
        pure
        override
        returns (uint256)
    {
        return 1;
    }

    function validate(
        address cToken
    )
        external
        view
        override
        returns (ValidationResult memory)
    {

        ValidationResult memory result;

        initialiseResult(
            result,
            "Compound",
            cToken
        );

        if (!result.contractExists) {
            return result;
        }

        // Underlying

        try ICToken(cToken).underlying()
        returns (address underlying)
        {
            result.underlyingAssetExists =
                isValidAddress(underlying);

            result.underlyingAsset =
                underlying;
        }
        catch {}

        // Comptroller

        try ICToken(cToken).comptroller()
        returns (address comptroller)
        {
            result.comptrollerExists =
                isValidAddress(comptroller);

            result.comptroller =
                comptroller;

            try ICompoundComptroller(comptroller)
                .getAllMarkets()
            returns (address[] memory markets)
            {
                result.listedMarkets =
                    markets.length;
            }
            catch {}

        }
        catch {}

        // Interest Rate Model

        try ICToken(cToken)
            .interestRateModel()
        returns (address irm)
        {
            result.interestRateModelExists =
                isValidAddress(irm);

            result.interestRateModel =
                irm;
        }
        catch {}

        // Exchange Rate

        try ICToken(cToken)
            .exchangeRateStored()
        returns (uint256 rate)
        {
            result.exchangeRateAvailable = true;
            result.exchangeRate = rate;
        }
        catch {}

        // Borrow Index

        try ICToken(cToken)
            .borrowIndex()
        returns (uint256 idx)
        {
            result.borrowIndexAvailable = true;
            result.borrowIndex = idx;
        }
        catch {}

        // Cash

        try ICToken(cToken)
            .getCash()
        returns (uint256 cash)
        {
            result.cashAvailable = true;
            result.cash = cash;
        }
        catch {}

        // Total Borrows

        try ICToken(cToken)
            .totalBorrows()
        returns (uint256 borrows)
        {
            result.totalBorrowsAvailable = true;
            result.totalBorrows = borrows;
        }
        catch {}

        // Total Reserves

        try ICToken(cToken)
            .totalReserves()
        returns (uint256 reserves)
        {
            result.totalReservesAvailable = true;
            result.totalReserves = reserves;
        }
        catch {}

        // Reserve Factor

        try ICToken(cToken)
            .reserveFactorMantissa()
        returns (uint256 factor)
        {
            result.reserveFactorAvailable = true;
            result.reserveFactorMantissa = factor;
        }
        catch {}

        return result;

    }

}