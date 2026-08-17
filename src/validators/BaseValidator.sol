// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../interfaces/IPoolValidator.sol";
import "../models/ValidationResult.sol";

/// @title BaseValidator
/// @notice Abstract base contract providing shared functionality for all
/// protocol validators.
abstract contract BaseValidator is IPoolValidator {

    // =====================================================
    // INITIALISE RESULT
    // =====================================================

   function initialiseResult(
    ValidationResult memory result,
    string memory protocol,
    address protocolAddress
)
    internal
    view
{
    result.protocolName = protocol;
    result.chainId = block.chainid;
    result.chainName = getChainName(block.chainid);
    result.validatedAt = block.timestamp;

    result.contractExists = contractExists(protocolAddress);
    result.contractCodeSize = contractCodeSize(protocolAddress);
}

    // =====================================================
    // CONTRACT HELPERS
    // =====================================================

    function contractExists(
        address target
    )
        internal
        view
        returns (bool)
    {
        return target.code.length > 0;
    }

    function contractCodeSize(
        address target
    )
        internal
        view
        returns (uint256)
    {
        return target.code.length;
    }

    function isValidAddress(
        address target
    )
        internal
        pure
        returns (bool)
    {
        return target != address(0);
    }

    // =====================================================
    // CHAIN HELPERS
    // =====================================================

    function getChainName(
        uint256 chainId
    )
        internal
        pure
        returns (string memory)
    {
        if (chainId == 1) {
            return "Ethereum";
        }

        if (chainId == 56) {
            return "BNB Smart Chain";
        }

        if (chainId == 137) {
            return "Polygon";
        }

        if (chainId == 42161) {
            return "Arbitrum";
        }

        if (chainId == 10) {
            return "Optimism";
        }

        if (chainId == 43114) {
            return "Avalanche";
        }

        if (chainId == 250) {
            return "Fantom";
        }

        if (chainId == 8453) {
            return "Base";
        }

        if (chainId == 324) {
            return "zkSync Era";
        }

        if (chainId == 59144) {
            return "Linea";
        }

        return "Unknown";
    }

    // =====================================================
    // SAFE HELPERS
    // =====================================================

    function safeAddress(
        address target
    )
        internal
        pure
        returns (address)
    {
        if (target == address(0)) {
            return address(0);
        }

        return target;
    }

    function safeBool(
        bool value
    )
        internal
        pure
        returns (bool)
    {
        return value;
    }

    function safeUint(
        uint256 value
    )
        internal
        pure
        returns (uint256)
    {
        return value;
    }
}