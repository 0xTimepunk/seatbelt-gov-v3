// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {GovV3StorageHelpers} from "aave-helpers/src/GovV3Helpers.sol";
import {IPayloadsControllerCore} from "aave-address-book/GovernanceV3.sol";
import {IV4Hub} from "./interfaces/IV4Hub.sol";
import {IV4Spoke} from "./interfaces/IV4Spoke.sol";

/// @title E2EPayloadV4
/// @notice E2E test for V4 payloads: snapshots Hub + Spoke state before/after execution.
contract E2EPayloadV4 is Script {
    function run(uint40 payloadId, address payloadsController, address[] calldata hubs, address[] calldata spokes)
        public
    {
        string memory basePath =
            string(abi.encodePacked("foundry/v4_", vm.toString(block.chainid), "_", vm.toString(payloadId)));

        // Before snapshots
        string memory beforeHubs = _snapshotHubs(hubs, "before_hubs");
        string memory beforeSpokes = _snapshotSpokes(spokes, "before_spokes");

        // Execute payload
        GovV3StorageHelpers.readyPayloadId(vm, IPayloadsControllerCore(payloadsController), payloadId);
        IPayloadsControllerCore(payloadsController).executePayload(payloadId);

        // After snapshots
        string memory afterHubs = _snapshotHubs(hubs, "after_hubs");
        string memory afterSpokes = _snapshotSpokes(spokes, "after_spokes");

        // Write snapshots
        vm.writeJson(beforeHubs, string(abi.encodePacked("./reports/", basePath, "_before_hubs.json")));
        vm.writeJson(afterHubs, string(abi.encodePacked("./reports/", basePath, "_after_hubs.json")));
        vm.writeJson(beforeSpokes, string(abi.encodePacked("./reports/", basePath, "_before_spokes.json")));
        vm.writeJson(afterSpokes, string(abi.encodePacked("./reports/", basePath, "_after_spokes.json")));

        console.log("Snapshots written to ./reports/");
    }

    function _snapshotHubs(address[] calldata hubs, string memory objKey) internal returns (string memory) {
        string memory json = objKey;

        for (uint256 h = 0; h < hubs.length; h++) {
            IV4Hub hub = IV4Hub(hubs[h]);
            string memory hubKey = string(abi.encodePacked(objKey, "_hub", vm.toString(h)));
            uint256 assetCount = hub.getAssetCount();

            vm.serializeAddress(hubKey, "address", hubs[h]);
            vm.serializeUint(hubKey, "assetCount", assetCount);

            for (uint256 i = 0; i < assetCount; i++) {
                IV4Hub.Asset memory asset = hub.getAsset(i);
                string memory aKey = string(abi.encodePacked(hubKey, "_a", vm.toString(i)));

                vm.serializeAddress(aKey, "underlying", asset.underlying);
                vm.serializeUint(aKey, "decimals", asset.decimals);
                vm.serializeUint(aKey, "liquidity", asset.liquidity);
                vm.serializeUint(aKey, "addedShares", asset.addedShares);
                vm.serializeUint(aKey, "drawnShares", asset.drawnShares);
                vm.serializeUint(aKey, "premiumShares", asset.premiumShares);
                vm.serializeUint(aKey, "drawnIndex", asset.drawnIndex);
                vm.serializeUint(aKey, "drawnRate", uint256(asset.drawnRate));
                vm.serializeUint(aKey, "liquidityFee", asset.liquidityFee);
                vm.serializeUint(aKey, "realizedFees", asset.realizedFees);
                vm.serializeUint(aKey, "swept", asset.swept);
                vm.serializeAddress(aKey, "irStrategy", asset.irStrategy);
                string memory aJson = vm.serializeUint(aKey, "lastUpdateTimestamp", asset.lastUpdateTimestamp);

                // Spoke data per asset
                uint256 spokeCount = hub.getSpokeCount(i);
                for (uint256 s = 0; s < spokeCount; s++) {
                    address spokeAddr = hub.getSpokeAddress(i, s);
                    IV4Hub.SpokeData memory sd = hub.getSpoke(i, spokeAddr);
                    string memory sdKey = string(abi.encodePacked(aKey, "_s", vm.toString(s)));

                    vm.serializeAddress(sdKey, "spoke", spokeAddr);
                    vm.serializeUint(sdKey, "drawnShares", sd.drawnShares);
                    vm.serializeUint(sdKey, "premiumShares", sd.premiumShares);
                    vm.serializeUint(sdKey, "addedShares", sd.addedShares);
                    vm.serializeUint(sdKey, "addCap", sd.addCap);
                    vm.serializeUint(sdKey, "drawCap", sd.drawCap);
                    vm.serializeUint(sdKey, "riskPremiumThreshold", sd.riskPremiumThreshold);
                    vm.serializeBool(sdKey, "active", sd.active);
                    string memory sdJson = vm.serializeBool(sdKey, "halted", sd.halted);

                    vm.serializeString(aKey, string(abi.encodePacked("spoke_", vm.toString(s))), sdJson);
                }

                vm.serializeString(hubKey, string(abi.encodePacked("asset_", vm.toString(i))), aJson);
            }

            string memory hubJson = vm.serializeUint(hubKey, "assetCount", assetCount);
            json = vm.serializeString(objKey, string(abi.encodePacked("hub_", vm.toString(h))), hubJson);
        }

        return json;
    }

    function _snapshotSpokes(address[] calldata spokes, string memory objKey) internal returns (string memory) {
        string memory json = objKey;

        for (uint256 s = 0; s < spokes.length; s++) {
            IV4Spoke spoke = IV4Spoke(spokes[s]);
            string memory sKey = string(abi.encodePacked(objKey, "_s", vm.toString(s)));
            uint256 reserveCount = spoke.getReserveCount();

            vm.serializeAddress(sKey, "address", spokes[s]);
            vm.serializeUint(sKey, "reserveCount", reserveCount);

            // Liquidation config
            IV4Spoke.LiquidationConfig memory liq = spoke.getLiquidationConfig();
            string memory lKey = string(abi.encodePacked(sKey, "_liq"));
            vm.serializeUint(lKey, "targetHealthFactor", liq.targetHealthFactor);
            vm.serializeUint(lKey, "healthFactorForMaxBonus", liq.healthFactorForMaxBonus);
            string memory lJson = vm.serializeUint(lKey, "liquidationBonusFactor", liq.liquidationBonusFactor);
            vm.serializeString(sKey, "liquidationConfig", lJson);

            for (uint256 r = 0; r < reserveCount; r++) {
                IV4Spoke.Reserve memory reserve = spoke.getReserve(r);
                string memory rKey = string(abi.encodePacked(sKey, "_r", vm.toString(r)));

                vm.serializeAddress(rKey, "underlying", reserve.underlying);
                vm.serializeAddress(rKey, "hub", reserve.hub);
                vm.serializeUint(rKey, "assetId", reserve.assetId);
                vm.serializeUint(rKey, "decimals", reserve.decimals);
                vm.serializeUint(rKey, "collateralRisk", reserve.collateralRisk);
                string memory rJson = vm.serializeUint(rKey, "dynamicConfigKey", reserve.dynamicConfigKey);

                vm.serializeString(sKey, string(abi.encodePacked("reserve_", vm.toString(r))), rJson);
            }

            string memory sJson = vm.serializeUint(sKey, "reserveCount", reserveCount);
            json = vm.serializeString(objKey, string(abi.encodePacked("spoke_", vm.toString(s))), sJson);
        }

        return json;
    }
}
