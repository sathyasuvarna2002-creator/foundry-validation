// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title IAavePool
/// @notice Minimal interface required for deterministic runtime validation
/// of Aave V3 architectural components.
interface IAavePool {

    // =====================================================
    // GOVERNANCE / REGISTRY
    // =====================================================

    /// @notice Returns the Address Provider (registry)
    function ADDRESSES_PROVIDER()
        external
        view
        returns (address);

    // =====================================================
    // FLASH LOANS
    // =====================================================

    /// @notice Total flash loan premium
    function FLASHLOAN_PREMIUM_TOTAL()
        external
        view
        returns (uint128);

    // =====================================================
    // RESERVE ARCHITECTURE
    // =====================================================

    function MAX_NUMBER_RESERVES()
        external
        view
        returns (uint16);

    function getReservesList()
        external
        view
        returns (address[] memory);

    // =====================================================
    // RESERVE DATA
    // =====================================================

    struct ReserveData {

        uint256 configuration;

        uint128 liquidityIndex;

        uint128 currentLiquidityRate;

        uint128 variableBorrowIndex;

        uint128 currentVariableBorrowRate;

        uint128 currentStableBorrowRate;

        uint40 lastUpdateTimestamp;

        uint16 id;

        address aTokenAddress;

        address stableDebtTokenAddress;

        address variableDebtTokenAddress;

        address interestRateStrategyAddress;

        uint128 accruedToTreasury;

        uint128 unbacked;

        uint128 isolationModeTotalDebt;
    }

    function getReserveData(
        address asset
    )
        external
        view
        returns (ReserveData memory);

    // =====================================================
    // PROTOCOL STATE
    // =====================================================

    /// @notice Returns whether the Pool is paused.
    function paused()
        external
        view
        returns (bool);

    /// @notice Returns the bridge protocol fee.
    function BRIDGE_PROTOCOL_FEE()
        external
        view
        returns (uint256);
}