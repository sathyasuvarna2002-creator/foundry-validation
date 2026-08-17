// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title ValidationResult
 * @notice Unified runtime validation schema for all supported DeFi protocols.
 *
 * @dev
 * - Every validator returns this exact structure.
 * - Financial metrics remain protocol-specific where applicable.
 * - Architectural evidence provides deterministic runtime support for
 *   AI-derived architectural findings.
 * - Unsupported values MUST return false / address(0) / 0 and MUST NEVER revert.
 */
struct ValidationResult {

    // =====================================================
    // PROTOCOL METADATA
    // =====================================================

    string protocolName;
    uint256 chainId;
    string chainName;

    // =====================================================
    // CONTRACT EXISTENCE
    // =====================================================

    bool contractExists;
    uint256 contractCodeSize;

    // =====================================================
    // ARCHITECTURAL RUNTIME EVIDENCE
    // =====================================================

    // ---------- Registry / Governance ----------

    bool addressProviderExists;
    address addressProvider;

    bool poolConfiguratorExists;
    address poolConfigurator;

    bool aclManagerExists;
    address aclManager;

    // ---------- Oracle ----------

    bool oracleExists;
    address oracle;

    // ---------- Upgradeability ----------

    bool upgradeableArchitectureDetected;

    // ---------- Reserve Architecture ----------

    bool reserveRegistryExists;
    uint256 reserveCount;

    // ---------- Flash Loans ----------

    bool flashLoanSupported;

    // ---------- Interest Strategy ----------

    bool interestRateStrategyExists;
    address interestRateStrategy;

    // ---------- Token Infrastructure ----------

    bool aTokenExists;
    address aToken;

    bool variableDebtTokenExists;
    address variableDebtToken;

    bool stableDebtTokenExists;
    address stableDebtToken;

    // ---------- Composability ----------

    bool multicallSupported;
    bool positionManagerSupported;

    // =====================================================
    // FINANCIAL RUNTIME METRICS
    // =====================================================

    // ---------- Exchange Rate ----------

    bool exchangeRateAvailable;
    uint256 exchangeRate;

    // ---------- Underlying Asset ----------

    bool underlyingAssetExists;
    address underlyingAsset;

    // ---------- Interest Rate Model ----------

    bool interestRateModelExists;
    address interestRateModel;

    // ---------- Governance Controller ----------
    // Venus / Compound = Comptroller
    // Aave = Address Provider (mapped for compatibility)

    bool comptrollerExists;
    address comptroller;

    // ---------- Borrow Tracking ----------

    bool borrowIndexAvailable;
    uint256 borrowIndex;

    // ---------- Liquidity ----------

    bool cashAvailable;
    uint256 cash;

    // ---------- Debt ----------

    bool totalBorrowsAvailable;
    uint256 totalBorrows;

    // ---------- Reserves ----------

    bool totalReservesAvailable;
    uint256 totalReserves;

    bool reserveFactorAvailable;
    uint256 reserveFactorMantissa;

    // ---------- Market Composition ----------

    uint256 listedMarkets;

    // =====================================================
    // VALIDATION EXECUTION METADATA
    // =====================================================

    bool runtimeValidationExecuted;
    bool runtimeValidationPassed;

    uint256 runtimeChecksPerformed;
    uint256 runtimeChecksPassed;

    uint256 architecturalEvidenceCount;

    uint256 validatedAt;
}

/**
 * =====================================================
 * SCHEMA DESIGN PRINCIPLES
 * =====================================================
 *
 * 1. Every protocol returns exactly this structure.
 *
 * 2. Unsupported protocol features MUST return:
 *      - false
 *      - address(0)
 *      - 0
 *    Validators MUST NOT revert.
 *
 * 3. Architectural evidence is protocol-agnostic.
 *    Validators should populate as many architectural
 *    fields as possible.
 *
 * 4. Financial runtime metrics are protocol-specific.
 *    They supplement—not replace—architectural evidence.
 *
 * 5. Runtime validation provides deterministic
 *    on-chain evidence only.
 *    Final reasoning and confidence are performed by the
 *    Evidence Fusion and Confidence Calibration layers.
 *
 * 6. Validation execution metadata records the quality
 *    and completeness of runtime validation.
 *
 * 7. The schema is extensible and supports future
 *    protocols without breaking compatibility.
 */