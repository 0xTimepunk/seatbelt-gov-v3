// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

/// @notice Emits V4 events from an unverified contract.
///         Proves eventDb decoding works without Tenderly verification.
contract V4UnverifiedEmitter {
    // Hub events
    event AddAsset(uint256 indexed assetId, address indexed underlying, uint8 decimals);
    event AddSpoke(uint256 indexed assetId, address indexed spoke);
    event UpdateSpokeConfig(uint256 indexed assetId, address indexed spoke, SpokeConfig config);

    // Spoke events
    event AddReserve(uint256 indexed reserveId, uint256 indexed assetId, address indexed hub);
    event UpdateReserveConfig(uint256 indexed reserveId, ReserveConfig config);
    event RegisterSpoke(address indexed spoke, bool registered);

    // AccessManager events
    event TargetFunctionRoleUpdated(address indexed target, bytes4 selector, uint64 indexed roleId);

    struct SpokeConfig {
        uint40 addCap;
        uint40 drawCap;
        uint24 riskPremiumThreshold;
        bool active;
        bool halted;
    }

    struct ReserveConfig {
        uint24 collateralRisk;
        bool paused;
        bool frozen;
        bool borrowable;
        bool receiveSharesEnabled;
    }

    function execute() external {
        emit AddAsset(0, address(uint160(0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2)), 18); // WETH
        emit AddSpoke(0, address(uint160(0xCAFE)));
        emit UpdateSpokeConfig(0, address(uint160(0xCAFE)), SpokeConfig(1000000, 500000, 500, true, false));
        emit AddReserve(0, 0, address(uint160(0xBEEF)));
        emit UpdateReserveConfig(0, ReserveConfig(7500, false, false, true, true));
        emit RegisterSpoke(address(uint160(0xCAFE)), true);
        emit TargetFunctionRoleUpdated(address(uint160(0xCAFE)), bytes4(0x12345678), 1);
    }
}
