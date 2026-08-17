// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IComptroller {

    function getAllMarkets()
        external
        view
        returns (address[] memory);

    function markets(
        address vToken
    )
        external
        view
        returns (
            bool isListed,
            uint256 collateralFactorMantissa
        );
}