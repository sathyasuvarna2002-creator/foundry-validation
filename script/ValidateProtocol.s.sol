
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "forge-std/console.sol";

import "../src/interfaces/IPoolValidator.sol";
import "../src/models/ValidationResult.sol";

import "../src/validators/VenusValidator.sol";
import "../src/validators/AaveValidator.sol";
import "../src/validators/CompoundValidator.sol";




contract ValidateProtocol is Script {

    // =====================================================
    // ENTRY POINT
    // =====================================================

    function run(
        string memory protocol,
        address protocolAddress,
        string memory rpcUrl
    )
        external
    {

        // =====================================================
        // CREATE MAINNET FORK
        // =====================================================

        uint256 forkId = vm.createFork(rpcUrl);
        vm.selectFork(forkId);

        console.log("");
        console.log("================================================");
        console.log("        Smart Contract Runtime Validation");
        console.log("================================================");

        console.log("Protocol:");
        console.log(protocol);

        console.log("Contract:");
        console.log(vm.toString(protocolAddress));

        console.log("Chain:");
        console.log(block.chainid);

        console.log("================================================");

        // =====================================================
        // SELECT VALIDATOR
        // =====================================================

        IPoolValidator validator =
            _getValidator(protocol);

        // =====================================================
        // EXECUTE VALIDATION
        // =====================================================

        ValidationResult memory result =
            validator.validate(protocolAddress);

        // =====================================================
        // DISPLAY RESULTS
        // =====================================================

        _logResults(result);

        // =====================================================
        // EXPORT JSON
        // =====================================================

        _writeJson(result);
    }

    // =====================================================
    // VALIDATOR FACTORY
    // =====================================================

    function _getValidator(
        string memory protocol
    )
        internal
        returns (IPoolValidator)
    {

        if (
            compareStrings(protocol, "Venus") ||
            compareStrings(protocol, "venus")
        ) {
            return new VenusValidator();
        }

        if (
            compareStrings(protocol, "Aave") ||
            compareStrings(protocol, "aave") ||
            compareStrings(protocol, "Aave V3")
        ) {
            return new AaveValidator();
        }

        if (
            compareStrings(protocol, "Compound") ||
            compareStrings(protocol, "compound")
        ) {
            return new CompoundValidator();
        }

        revert("Unsupported protocol");
    }

    // =====================================================
// LOG RESULTS
// =====================================================

function _logResults(
    ValidationResult memory result
)
    internal
    view
{

    console.log("");
    console.log("================================================");
    console.log("        VALIDATION SUMMARY");
    console.log("================================================");

    console.log("Protocol:");
    console.log(result.protocolName);

    console.log("Chain:");
    console.log(result.chainName);

    console.log("Chain ID:");
    console.log(result.chainId);

    console.log("Contract Exists:");
    console.log(result.contractExists);

    console.log("Code Size:");
    console.log(result.contractCodeSize);

    console.log("");

    // =====================================================
    // ARCHITECTURAL EVIDENCE
    // =====================================================

    console.log("================================================");
    console.log("ARCHITECTURAL EVIDENCE");
    console.log("================================================");

    console.log("Address Provider:");
    console.log(result.addressProviderExists);

    if(result.addressProviderExists){
        console.log(vm.toString(result.addressProvider));
    }

    console.log("----------------------------------------");

    console.log("Pool Configurator:");
    console.log(result.poolConfiguratorExists);

    if(result.poolConfiguratorExists){
        console.log(vm.toString(result.poolConfigurator));
    }

    console.log("----------------------------------------");

    console.log("ACL Manager:");
    console.log(result.aclManagerExists);

    if(result.aclManagerExists){
        console.log(vm.toString(result.aclManager));
    }

    console.log("----------------------------------------");

    console.log("Price Oracle:");
    console.log(result.oracleExists);

    if(result.oracleExists){
        console.log(vm.toString(result.oracle));
    }

    console.log("----------------------------------------");

    console.log("Registry / Proxy Architecture:");
    console.log(result.upgradeableArchitectureDetected);

    console.log("----------------------------------------");

    console.log("Reserve Registry:");
    console.log(result.reserveRegistryExists);

    console.log("Reserve Count:");
    console.log(result.reserveCount);

    console.log("----------------------------------------");

    console.log("Interest Strategy:");
    console.log(result.interestRateStrategyExists);

    if(result.interestRateStrategyExists){
        console.log(vm.toString(result.interestRateStrategy));
    }

    console.log("----------------------------------------");

    console.log("aToken:");
    console.log(result.aTokenExists);

    if(result.aTokenExists){
        console.log(vm.toString(result.aToken));
    }

    console.log("----------------------------------------");

    console.log("Variable Debt Token:");
    console.log(result.variableDebtTokenExists);

    if(result.variableDebtTokenExists){
        console.log(vm.toString(result.variableDebtToken));
    }

    console.log("----------------------------------------");

    console.log("Stable Debt Token:");
    console.log(result.stableDebtTokenExists);

    if(result.stableDebtTokenExists){
        console.log(vm.toString(result.stableDebtToken));
    }

    console.log("----------------------------------------");

    console.log("Flash Loan Supported:");
    console.log(result.flashLoanSupported);

    console.log("");

    // =====================================================
    // FINANCIAL METRICS
    // =====================================================

    console.log("================================================");
    console.log("FINANCIAL METRICS");
    console.log("================================================");

    console.log("Listed Markets:");
    console.log(result.listedMarkets);

    console.log("Reserve Factor:");
    console.log(result.reserveFactorMantissa);

    console.log("");

    // =====================================================
    // RUNTIME VALIDATION
    // =====================================================

    console.log("================================================");
    console.log("RUNTIME VALIDATION");
    console.log("================================================");

    console.log("Executed:");
    console.log(result.runtimeValidationExecuted);

    console.log("Passed:");
    console.log(result.runtimeValidationPassed);

    console.log("Checks Performed:");
    console.log(result.runtimeChecksPerformed);

    console.log("Checks Passed:");
    console.log(result.runtimeChecksPassed);

    console.log("Architectural Evidence:");
    console.log(result.architecturalEvidenceCount);

    console.log("");

    console.log("Validated At:");
    console.log(result.validatedAt);

    console.log("================================================");
}

function _writeJson(
    ValidationResult memory result
)
    internal
{

    string memory objectKey = "validation";

    // =====================================================
    // PROTOCOL METADATA
    // =====================================================

    vm.serializeString(
        objectKey,
        "protocolName",
        result.protocolName
    );

    vm.serializeUint(
        objectKey,
        "chainId",
        result.chainId
    );

    vm.serializeString(
        objectKey,
        "chainName",
        result.chainName
    );

    // =====================================================
    // CONTRACT
    // =====================================================

    vm.serializeBool(
        objectKey,
        "contractExists",
        result.contractExists
    );

    vm.serializeUint(
        objectKey,
        "contractCodeSize",
        result.contractCodeSize
    );

    // =====================================================
    // ARCHITECTURAL EVIDENCE
    // =====================================================

    vm.serializeBool(
        objectKey,
        "addressProviderExists",
        result.addressProviderExists
    );

    vm.serializeAddress(
        objectKey,
        "addressProvider",
        result.addressProvider
    );

    vm.serializeBool(
        objectKey,
        "poolConfiguratorExists",
        result.poolConfiguratorExists
    );

    vm.serializeAddress(
        objectKey,
        "poolConfigurator",
        result.poolConfigurator
    );

    vm.serializeBool(
        objectKey,
        "aclManagerExists",
        result.aclManagerExists
    );

    vm.serializeAddress(
        objectKey,
        "aclManager",
        result.aclManager
    );

    vm.serializeBool(
        objectKey,
        "oracleExists",
        result.oracleExists
    );

    vm.serializeAddress(
        objectKey,
        "oracle",
        result.oracle
    );

    vm.serializeBool(
        objectKey,
        "upgradeableArchitectureDetected",
        result.upgradeableArchitectureDetected
    );

    vm.serializeBool(
        objectKey,
        "reserveRegistryExists",
        result.reserveRegistryExists
    );

    vm.serializeUint(
        objectKey,
        "reserveCount",
        result.reserveCount
    );

    vm.serializeBool(
        objectKey,
        "flashLoanSupported",
        result.flashLoanSupported
    );

    vm.serializeBool(
        objectKey,
        "interestRateStrategyExists",
        result.interestRateStrategyExists
    );

    vm.serializeAddress(
        objectKey,
        "interestRateStrategy",
        result.interestRateStrategy
    );

    vm.serializeBool(
        objectKey,
        "aTokenExists",
        result.aTokenExists
    );

    vm.serializeAddress(
        objectKey,
        "aToken",
        result.aToken
    );

    vm.serializeBool(
        objectKey,
        "variableDebtTokenExists",
        result.variableDebtTokenExists
    );

    vm.serializeAddress(
        objectKey,
        "variableDebtToken",
        result.variableDebtToken
    );

    vm.serializeBool(
        objectKey,
        "stableDebtTokenExists",
        result.stableDebtTokenExists
    );

    vm.serializeAddress(
        objectKey,
        "stableDebtToken",
        result.stableDebtToken
    );

    vm.serializeBool(
        objectKey,
        "multicallSupported",
        result.multicallSupported
    );

    vm.serializeBool(
        objectKey,
        "positionManagerSupported",
        result.positionManagerSupported
    );

    // ---------- Continue with Part 3B ----------


    // =====================================================
    // FINANCIAL RUNTIME METRICS
    // =====================================================

    vm.serializeBool(
        objectKey,
        "exchangeRateAvailable",
        result.exchangeRateAvailable
    );

    vm.serializeUint(
        objectKey,
        "exchangeRate",
        result.exchangeRate
    );

    vm.serializeBool(
        objectKey,
        "underlyingAssetExists",
        result.underlyingAssetExists
    );

    vm.serializeAddress(
        objectKey,
        "underlyingAsset",
        result.underlyingAsset
    );

    vm.serializeBool(
        objectKey,
        "interestRateModelExists",
        result.interestRateModelExists
    );

    vm.serializeAddress(
        objectKey,
        "interestRateModel",
        result.interestRateModel
    );

    vm.serializeBool(
        objectKey,
        "comptrollerExists",
        result.comptrollerExists
    );

    vm.serializeAddress(
        objectKey,
        "comptroller",
        result.comptroller
    );

    vm.serializeBool(
        objectKey,
        "borrowIndexAvailable",
        result.borrowIndexAvailable
    );

    vm.serializeUint(
        objectKey,
        "borrowIndex",
        result.borrowIndex
    );

    vm.serializeBool(
        objectKey,
        "cashAvailable",
        result.cashAvailable
    );

    vm.serializeUint(
        objectKey,
        "cash",
        result.cash
    );

    vm.serializeBool(
        objectKey,
        "totalBorrowsAvailable",
        result.totalBorrowsAvailable
    );

    vm.serializeUint(
        objectKey,
        "totalBorrows",
        result.totalBorrows
    );

    vm.serializeBool(
        objectKey,
        "totalReservesAvailable",
        result.totalReservesAvailable
    );

    vm.serializeUint(
        objectKey,
        "totalReserves",
        result.totalReserves
    );

    vm.serializeBool(
        objectKey,
        "reserveFactorAvailable",
        result.reserveFactorAvailable
    );

    vm.serializeUint(
        objectKey,
        "reserveFactorMantissa",
        result.reserveFactorMantissa
    );

    vm.serializeUint(
        objectKey,
        "listedMarkets",
        result.listedMarkets
    );

    // ---------- Continue with Part 3C ----------

        // =====================================================
    // RUNTIME VALIDATION METADATA
    // =====================================================

    vm.serializeBool(
        objectKey,
        "runtimeValidationExecuted",
        result.runtimeValidationExecuted
    );

    vm.serializeBool(
        objectKey,
        "runtimeValidationPassed",
        result.runtimeValidationPassed
    );

    vm.serializeUint(
        objectKey,
        "runtimeChecksPerformed",
        result.runtimeChecksPerformed
    );

    vm.serializeUint(
        objectKey,
        "runtimeChecksPassed",
        result.runtimeChecksPassed
    );

    vm.serializeUint(
        objectKey,
        "architecturalEvidenceCount",
        result.architecturalEvidenceCount
    );

    string memory finalJson = vm.serializeUint(
        objectKey,
        "validatedAt",
        result.validatedAt
    );

    vm.writeJson(
        finalJson,
        "./output/validation.json"
    );

    console.log("");
    console.log("================================================");
    console.log("Validation written to output/validation.json");
    console.log("================================================");
}

// =====================================================
// STRING COMPARISON
// =====================================================

function compareStrings(
    string memory a,
    string memory b
)
    internal
    pure
    returns (bool)
{
    return keccak256(bytes(a)) == keccak256(bytes(b));
}

}
