// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IVToken {

    function underlying()
        external
        view
        returns (address);

    function balanceOf(
        address account
    )
        external
        view
        returns (uint256);

    function totalSupply()
        external
        view
        returns (uint256);

    function exchangeRateStored()
        external
        view
        returns (uint256);

    function exchangeRateCurrent()
        external
        returns (uint256);

    function comptroller()
        external
        view
        returns (address);

    function totalBorrows()
        external
        view
        returns (uint256);

    function totalReserves()
        external
        view
        returns (uint256);

    function borrowIndex()
        external
        view
        returns (uint256);

    function reserveFactorMantissa()
        external
        view
        returns (uint256);

    function interestRateModel()
        external
        view
        returns (address);

    function getCash()
        external
        view
        returns (uint256);
}