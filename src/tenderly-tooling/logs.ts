import { Abi, Address, Client, decodeEventLog, Hex } from "viem";
import { addAssetSymbol, findAsset, findV4Asset, prettifyNumber } from "./utils";

type LogType = {
  topics: [Hex];
  data: Hex;
  address: Address;
  eventName?: string;
  args?: any;
};

interface ParseLogsArgs {
  logs: LogType[];
  eventDb: Abi;
}

export function parseLogs({ logs, eventDb }: ParseLogsArgs) {
  const parsedLogs = logs.map((log) => {
    try {
      const decoded = decodeEventLog({
        data: log.data,
        topics: log.topics,
        abi: eventDb,
      });
      return { ...log, ...decoded };
    } catch (e) {
      return log;
    }
  });

  return parsedLogs;
}

const knownAssetFields = ["asset", "token", "reserve", "fromToken", "toToken"];
const knownV4AssetFields = ["underlying", "spoke", "hub"];
/**
 * Opinionated log formatter, based on known events
 * @param client
 * @param logs
 * @returns
 */
export function enhanceLogs(client: Client, logs: LogType[]) {
  return Promise.all(
    logs.map(async (log) => {
      // only for encoded events
      if (log.args && log.eventName) {
        const argKeys = Object.keys(log.args);
        if (
          ["Transfer", "Approval", "Burn", "Mint", "BalanceTransfer"].includes(
            log.eventName,
          )
        ) {
          const asset = await findAsset(client, log.address);
          for (const key of argKeys) {
            if (["value", "amount", "wad"].includes(key)) {
              log.args[key] = prettifyNumber({
                value: log.args[key],
                decimals: asset.decimals,
                showDecimals: true,
              });
            }
          }
        }

        if (["Mint", "ReserveDataUpdated", "Burn"].includes(log.eventName)) {
          // fields formatted by the asset decimal
          for (const key of argKeys) {
            if (
              ["liquidityIndex", "variableBorrowIndex", "index"].includes(key)
            ) {
              log.args[key] = prettifyNumber({
                value: log.args[key],
                decimals: 27,
                showDecimals: true,
              });
            }
          }
        }

        if (
          ["Withdraw", "Supply", "Deposit"].includes(log.eventName) &&
          log.args.reserve &&
          log.args.amount
        ) {
          const asset = await findAsset(client, log.args.reserve);
          log.args.amount = prettifyNumber({
            showDecimals: true,
            value: log.args.amount,
            decimals: asset.decimals,
          });
        }

        if (
          ["ReserveFactorChanged"].includes(log.eventName) &&
          log.args.factor
        ) {
          log.args.factor = prettifyNumber({
            suffix: "%",
            value: log.args.factor,
            decimals: 2,
          });
        }

        // V4 Hub events — format amounts using asset decimals from Hub
        if (
          [
            "Add",
            "Remove",
            "Draw",
            "Restore",
            "MintFeeShares",
            "Sweep",
            "Reclaim",
          ].includes(log.eventName) &&
          log.args.assetId !== undefined
        ) {
          try {
            const asset = await findV4Asset(
              client,
              log.address,
              Number(log.args.assetId),
            );
            for (const key of argKeys) {
              if (
                [
                  "shares",
                  "amount",
                  "drawnShares",
                  "drawnAmount",
                  "premiumAmount",
                  "assets",
                ].includes(key)
              ) {
                log.args[key] = prettifyNumber({
                  value: log.args[key],
                  decimals: asset.decimals,
                  showDecimals: true,
                });
              }
            }
          } catch (e) {}
        }

        // V4 Hub events — RAY-scaled fields
        if (
          ["Restore", "RefreshPremium", "ReportDeficit"].includes(
            log.eventName,
          ) &&
          log.args.premiumDelta
        ) {
          const pd = log.args.premiumDelta;
          if (pd.offsetRayDelta !== undefined) {
            pd.offsetRayDelta = prettifyNumber({
              value: pd.offsetRayDelta,
              decimals: 27,
              showDecimals: true,
            });
          }
          if (pd.restoredPremiumRay !== undefined) {
            pd.restoredPremiumRay = prettifyNumber({
              value: pd.restoredPremiumRay,
              decimals: 27,
              showDecimals: true,
            });
          }
        }

        // V4 Hub config events — BPS fields
        if (
          log.eventName === "UpdateSpokeConfig" &&
          log.args.config
        ) {
          if (log.args.config.riskPremiumThreshold !== undefined) {
            log.args.config.riskPremiumThreshold = prettifyNumber({
              value: log.args.config.riskPremiumThreshold,
              decimals: 2,
              suffix: "%",
            });
          }
        }

        if (
          log.eventName === "UpdateAssetConfig" &&
          log.args.config
        ) {
          if (log.args.config.liquidityFee !== undefined) {
            log.args.config.liquidityFee = prettifyNumber({
              value: log.args.config.liquidityFee,
              decimals: 2,
              suffix: "%",
            });
          }
        }

        // V4 Spoke config events — BPS fields
        if (
          log.eventName === "UpdateReserveConfig" &&
          log.args.config
        ) {
          if (log.args.config.collateralRisk !== undefined) {
            log.args.config.collateralRisk = prettifyNumber({
              value: log.args.config.collateralRisk,
              decimals: 2,
              suffix: "%",
            });
          }
        }

        if (
          [
            "AddDynamicReserveConfig",
            "UpdateDynamicReserveConfig",
          ].includes(log.eventName) &&
          log.args.config
        ) {
          if (log.args.config.collateralFactor !== undefined) {
            log.args.config.collateralFactor = prettifyNumber({
              value: log.args.config.collateralFactor,
              decimals: 2,
              suffix: "%",
            });
          }
          if (log.args.config.liquidationFee !== undefined) {
            log.args.config.liquidationFee = prettifyNumber({
              value: log.args.config.liquidationFee,
              decimals: 2,
              suffix: "%",
            });
          }
        }

        // V4 interest rate data — RAY-scaled
        if (log.eventName === "UpdateInterestRateData") {
          for (const key of [
            "optimalUsageRatio",
            "baseDrawnRate",
            "rateGrowthBeforeOptimal",
            "rateGrowthAfterOptimal",
          ]) {
            if (log.args[key] !== undefined) {
              log.args[key] = prettifyNumber({
                value: log.args[key],
                decimals: 27,
                showDecimals: true,
              });
            }
          }
        }

        // Finally append symbol to known asset keys (V3)
        for (const key of argKeys) {
          if (knownAssetFields.includes(key)) {
            const asset = await findAsset(client, log.args[key]);
            log.args[key] = addAssetSymbol(asset, log.args[key]);
          }
        }

        // Append symbol to V4 address fields
        for (const key of argKeys) {
          if (knownV4AssetFields.includes(key) && typeof log.args[key] === "string" && log.args[key].startsWith("0x")) {
            try {
              const asset = await findAsset(client, log.args[key]);
              if (asset.symbol !== "unknown") {
                log.args[key] = addAssetSymbol(asset, log.args[key]);
              }
            } catch (e) {}
          }
        }
        return log;
      }
      return log;
    }),
  );
}
