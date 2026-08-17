// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title IAddressesProvider
/// @notice Minimal interface for retrieving Aave V3 architectural components
/// used during deterministic runtime validation.
interface IAddressesProvider {

    /// @notice Returns the Pool contract.
    function getPool()
        external
        view
        returns (address);

    /// @notice Returns the PoolConfigurator contract.
    function getPoolConfigurator()
        external
        view
        returns (address);

    /// @notice Returns the ACL Manager.
    function getACLManager()
        external
        view
        returns (address);

    /// @notice Returns the Price Oracle.
    function getPriceOracle()
        external
        view
        returns (address);
}