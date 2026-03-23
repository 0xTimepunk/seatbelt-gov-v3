// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

/// @notice Minimal Hub interface for E2E snapshotting.
/// @dev Inlined from aave-v4 v0.5.11 IHub.sol / IHubBase.sol.
///      Ideally this should be imported from the aave-v4 origin repo once remappings are resolved.
interface IV4Hub {
    struct Asset {
        uint120 liquidity;
        uint120 realizedFees;
        uint8 decimals;
        uint120 addedShares;
        uint120 swept;
        int200 premiumOffsetRay;
        uint120 drawnShares;
        uint120 premiumShares;
        uint16 liquidityFee;
        uint120 drawnIndex;
        uint96 drawnRate;
        uint40 lastUpdateTimestamp;
        address underlying;
        address irStrategy;
        address feeReceiver;
        address reinvestmentController;
    }

    struct SpokeData {
        uint120 drawnShares;
        uint120 premiumShares;
        int200 premiumOffsetRay;
        uint120 addedShares;
        uint40 addCap;
        uint40 drawCap;
        uint24 riskPremiumThreshold;
        bool active;
        bool halted;
        uint200 deficitRay;
    }

    function getAssetCount() external view returns (uint256);
    function getAsset(uint256 assetId) external view returns (Asset memory);
    function getSpokeCount(uint256 assetId) external view returns (uint256);
    function getSpokeAddress(uint256 assetId, uint256 index) external view returns (address);
    function getSpoke(uint256 assetId, address spoke) external view returns (SpokeData memory);
}
