// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./BaseValidator.sol";
import "../interfaces/IAavePool.sol";
import "../interfaces/IAddressesProvider.sol";
import "../models/ValidationResult.sol";

contract AaveValidator is BaseValidator {

    function protocolName()
        external
        pure
        override
        returns (string memory)
    {
        return "Aave";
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
        address poolAddress
    )
        external
        view
        override
        returns (ValidationResult memory)
    {
        ValidationResult memory result;

        initialiseResult(
            result,
            "Aave",
            poolAddress
        );

        if (!result.contractExists) {
            return result;
        }

        IAavePool pool = IAavePool(poolAddress);
        result.runtimeValidationExecuted = true;
        uint256 checksPerformed = 0;
        uint256 checksPassed = 0;

        // =====================================================
        // ADDRESS PROVIDER (Governance Registry)
        // =====================================================
        try pool.ADDRESSES_PROVIDER()
        returns (address provider)
        {
            checksPerformed++;

            result.addressProviderExists = isValidAddress(provider);
            result.addressProvider = provider;

            // Backwards compatibility
            result.comptrollerExists = result.addressProviderExists;
            result.comptroller = provider;

            if (result.addressProviderExists) {
                checksPassed++;
            }

            if (result.addressProviderExists) {

                IAddressesProvider ap =
                    IAddressesProvider(provider);

                // -------------------------------------------------
                // Pool Configurator
                // -------------------------------------------------

                try ap.getPoolConfigurator()
                returns (address configurator)
                {
                    checksPerformed++;

                    result.poolConfiguratorExists =
                        isValidAddress(configurator);

                    result.poolConfigurator =
                        configurator;

                    if (result.poolConfiguratorExists) {
                        checksPassed++;
                    }
                }
                catch {}

                // -------------------------------------------------
                // ACL Manager
                // -------------------------------------------------

                try ap.getACLManager()
                returns (address acl)
                {
                    checksPerformed++;

                    result.aclManagerExists =
                        isValidAddress(acl);

                    result.aclManager =
                        acl;

                    if (result.aclManagerExists) {
                        checksPassed++;
                    }
                }
                catch {}

                // -------------------------------------------------
                // Oracle
                // -------------------------------------------------

                try ap.getPriceOracle()
                returns (address oracle)
                {
                    checksPerformed++;

                    result.oracleExists =
                        isValidAddress(oracle);

                    result.oracle =
                        oracle;

                    if (result.oracleExists) {
                        checksPassed++;
                    }
                }
                catch {}

                // -------------------------------------------------
                // Pool
                // -------------------------------------------------

                try ap.getPool()
                returns (address)
                {
                    checksPerformed++;

                    result.upgradeableArchitectureDetected = isValidAddress(provider);
                    if (result.upgradeableArchitectureDetected) {
                        checksPassed++;
                    }
                }
                catch {}
            }
        }
        catch {}

        // =====================================================
        // RESERVE ARCHITECTURE
        // =====================================================

        try pool.getReservesList()
        returns (address[] memory reserves)
        {
            checksPerformed++;

            result.reserveRegistryExists = true;
            result.reserveCount = reserves.length;

            // Backwards compatibility
            result.listedMarkets = reserves.length;

            if (result.reserveRegistryExists) {
                checksPassed++;
            }

            // FIX #3: Increment checksPerformed BEFORE the if block
            checksPerformed++;

            if (reserves.length > 0) {

                checksPassed++;

                try pool.getReserveData(reserves[0])
                returns (IAavePool.ReserveData memory reserve)
                {
                    checksPerformed++;

                    // Token Infrastructure
                    result.aToken =
                        reserve.aTokenAddress;

                    result.variableDebtToken =
                        reserve.variableDebtTokenAddress;

                    result.stableDebtToken =
                        reserve.stableDebtTokenAddress;

                    result.aTokenExists =
                        isValidAddress(result.aToken);

                    result.variableDebtTokenExists =
                        isValidAddress(result.variableDebtToken);

                    result.stableDebtTokenExists =
                        isValidAddress(result.stableDebtToken);

                    bool tokenInfrastructureValid =
                        result.aTokenExists &&
                        result.variableDebtTokenExists &&
                        result.stableDebtTokenExists;

                    if (tokenInfrastructureValid) {
                        checksPassed++;
                    }

                    // Interest Rate Strategy
                    checksPerformed++;

                    result.interestRateStrategy =
                        reserve.interestRateStrategyAddress;

                    result.interestRateStrategyExists =
                        isValidAddress(
                            result.interestRateStrategy
                        );

                    if (result.interestRateStrategyExists) {
                        checksPassed++;
                    }
                }
                catch {}

            }   // FIX #1: CLOSES if (reserves.length > 0)

        }
        catch {}

        // =====================================================
        // FLASH LOANS
        // =====================================================

        try pool.FLASHLOAN_PREMIUM_TOTAL()
        returns (uint128 premium)
        {
            checksPerformed++;

            result.flashLoanSupported = true;

            result.reserveFactorAvailable = true;
            result.reserveFactorMantissa =
                uint256(premium);

            if (result.flashLoanSupported) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // MAXIMUM RESERVES
        // =====================================================

        try pool.MAX_NUMBER_RESERVES()
        returns (uint16 maxReserves)
        {
            checksPerformed++;

            // Runtime evidence: require actual value, not just callable
            if (maxReserves > 0) {
                checksPassed++;
            }
        }
        catch {}

        // =====================================================
        // COMPOSABILITY -- MULTICALL
        // =====================================================
        // ValidationResult.multicallSupported was declared on the shared
        // schema but never populated by any validator in this repo (Aave,
        // Compound, or Venus) -- it silently kept its default `false`.
        // There is no getter that reports "multicall is supported"; the
        // Pool inherits the OZ-style Multicall pattern (batched calls via
        // delegatecall), so the only way to detect it is to actually
        // invoke multicall() and see whether the selector exists.
        //
        // Called with an EMPTY calls array so the delegatecall loop body
        // never executes -- this makes no state changes regardless of
        // call type. staticcall is used anyway to keep this check
        // provably read-only, matching validate()'s `view` contract and
        // this schema's "MUST NOT revert" rule.
        {
            bytes[] memory noCalls = new bytes[](0);

            (bool multicallOk, ) = poolAddress.staticcall(
                abi.encodeWithSignature(
                    "multicall(bytes[])",
                    noCalls
                )
            );

            checksPerformed++;
            result.multicallSupported = multicallOk;

            if (result.multicallSupported) {
                checksPassed++;
            }
        }

        // =====================================================
        // COMPOSABILITY -- POSITION MANAGER
        // =====================================================
        // Same gap as multicallSupported above -- never populated.
        // Aave v3.3 added per-user position-manager delegation, exposed
        // via IPool.isApprovedPositionManager(address user, address
        // positionManager) returns (bool) -- confirmed against the real
        // interface at aave-dao/aave-v3-origin/src/contracts/interfaces/
        // IPool.sol. Checked here for selector existence only (dummy
        // zero addresses -- this checks whether the function exists and
        // is callable, not any specific user's delegation state, exactly
        // the same "is this capability present" posture as every other
        // check in this validator).
        //
        // Earlier version of this check called a guessed selector,
        // `isPositionManager(address,address)`, which does not exist on
        // the real interface -- corrected here to the verified name
        // after that guess predictably returned false against a live
        // deployment. Left as a cautionary note: a `false` result here
        // is only meaningful once the selector itself is confirmed
        // correct, same caveat that applied before this fix.
        {
            (bool positionManagerOk, ) = poolAddress.staticcall(
                abi.encodeWithSignature(
                    "isApprovedPositionManager(address,address)",
                    address(0),
                    address(0)
                )
            );

            checksPerformed++;
            result.positionManagerSupported = positionManagerOk;

            if (result.positionManagerSupported) {
                checksPassed++;
            }
        }

        // =====================================================
        // RUNTIME VALIDATION SUMMARY
        // =====================================================

        result.runtimeChecksPerformed = checksPerformed;
        result.runtimeChecksPassed = checksPassed;

        result.architecturalEvidenceCount = checksPassed;

        result.runtimeValidationPassed =
            checksPerformed > 0 &&
            ((checksPassed * 100) / checksPerformed >= 80);

        result.validatedAt = block.timestamp;

        return result;

    }   // FIX #2: CLOSES validate() - removed duplicate return

}   // closes contract AaveValidator
