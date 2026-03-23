/**
 * Baseline report — no V4 event decoding, no address book, no state.ts formatting.
 * Shows what seatbelt produces WITHOUT our changes.
 *
 * Run: PAYLOAD_ID=420 bun script/devnet/smoke-test-v4-baseline.ts
 */
import "dotenv/config";
import {
  tenderly_simVnet,
  IPayloadsController_ABI,
  getPayloadStorageOverrides,
} from "@bgd-labs/toolbox";
import { renderTenderlyReport } from "../../src/tenderly-tooling/tenderly-report";
import { getMdContractName } from "../../src/tenderly-tooling/utils";
import { createPublicClient, http, encodeFunctionData, type Address } from "viem";
import { mainnet } from "viem/chains";
import { writeFileSync, mkdirSync, existsSync } from "fs";

const VNET_ID = "9aaf08fb-074d-4693-ab7d-ff12b0f68dc7";
const PC: Address = "0xdAbad81aF85554E9ae636395611C58F7eC1aAEc5";
const PAYLOAD_ID = Number(process.env.PAYLOAD_ID || "420");
const EOA = "0xD73a92Be73EfbFcF3854433A5FcbAbF9c1316073";

const tenderlyConfig = {
  projectSlug: process.env.TENDERLY_PROJECT_SLUG!,
  accountSlug: process.env.TENDERLY_ACCOUNT!,
  accessToken: process.env.TENDERLY_ACCESS_TOKEN!,
};

const vnetInfo = await (await fetch(
  `https://api.tenderly.co/api/v1/account/${tenderlyConfig.accountSlug}/project/${tenderlyConfig.projectSlug}/vnets/${VNET_ID}`,
  { headers: { "X-Access-Key": tenderlyConfig.accessToken } },
)).json();
const DEVNET_RPC = vnetInfo.rpcs?.find((r: any) => r.name === "Admin RPC")?.url;

const client = createPublicClient({ chain: mainnet, transport: http(DEVNET_RPC) });

async function main() {
  console.log(`Baseline report (no V4 fixes) — Payload ${PAYLOAD_ID}\n`);

  const overrides = await getPayloadStorageOverrides(client as any, PC, PAYLOAD_ID);

  const simResult = await tenderly_simVnet(VNET_ID, tenderlyConfig, {
    network_id: "1",
    from: EOA, to: PC,
    input: encodeFunctionData({ abi: IPayloadsController_ABI, functionName: "executePayload", args: [PAYLOAD_ID] }),
    gas_limit: 16_000_000, gas_price: "0", value: "0", save: true, save_if_fails: true,
    state_objects: { [PC]: { storage: Object.fromEntries(overrides.map((o) => [o.slot, o.value])) } },
  });

  const payload = await client.readContract({
    address: PC, abi: IPayloadsController_ABI, functionName: "getPayloadById", args: [PAYLOAD_ID],
  }) as any;

  const { report } = await renderTenderlyReport({
    payloadId: PAYLOAD_ID,
    payload: {
      creator: payload.creator, maximumAccessLevelRequired: payload.maximumAccessLevelRequired,
      state: payload.state, actions: payload.actions, createdAt: Number(payload.createdAt),
      queuedAt: 0, executedAt: 0, delay: 0, gracePeriod: 0, expirationTime: 0, cancelledAt: 0,
    },
    onchainLogs: { createdLog: { transactionHash: "0x00" as any, blockNumber: 0 } },
    sim: simResult,
    client: client as any,
    config: { etherscanApiKey: "" },
    eventCache: [], // empty — no event decoding at all
    getContractName: (sim, address) => getMdContractName(sim.contracts, address), // no address book
  });

  console.log(report);

  if (!existsSync("./reports")) mkdirSync("./reports", { recursive: true });
  writeFileSync("./reports/v4-smoke-test-baseline.md", report);
  console.log("Written to reports/v4-smoke-test-baseline.md");
}

main().catch(console.error);
