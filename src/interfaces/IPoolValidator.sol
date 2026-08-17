// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../models/ValidationResult.sol";

interface IPoolValidator {

    /// @notice Returns the protocol name.
    function protocolName()
        external
        pure
        returns (string memory);

    /// @notice Returns the expected blockchain network.
    function expectedChainId()
        external
        pure
        returns (uint256);

    /// @notice Performs runtime validation and returns a standardised result.
    function validate(
        address protocolAddress
    )
        external
        view
        returns (ValidationResult memory);

}