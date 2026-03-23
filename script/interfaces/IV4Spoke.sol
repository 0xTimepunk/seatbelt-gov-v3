// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

/// @notice Minimal Spoke interface for E2E snapshotting.
/// @dev Inlined from aave-v4 v0.5.11 ISpoke.sol.
///      Ideally this should be imported from the aave-v4 origin repo once remappings are resolved.
interface IV4Spoke {
    struct Reserve {
        address underlying;
        address hub;
        uint16 assetId;
        uint8 decimals;
        uint24 collateralRisk;
        uint8 flags; // packed ReserveFlags
        uint32 dynamicConfigKey;
    }

    struct LiquidationConfig {
        uint128 targetHealthFactor;
        uint64 healthFactorForMaxBonus;
        uint16 liquidationBonusFactor;
    }

    struct DynamicReserveConfig {
        uint16 collateralFactor;
        uint32 maxLiquidationBonus;
        uint16 liquidationFee;
    }

    function getReserveCount() external view returns (uint256);
    function getReserve(uint256 reserveId) external view returns (Reserve memory);
    function getLiquidationConfig() external view returns (LiquidationConfig memory);
    function getDynamicReserveConfig(uint256 reserveId, uint32 dynamicConfigKey) external view returns (DynamicReserveConfig memory);
}
