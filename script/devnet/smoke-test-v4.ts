/**
 * Full V4 smoke test against existing Tenderly devnet.
 *
 * Simulates executePayload via Tenderly VNet API, then renders a full seatbelt report.
 *
 * Run via: ./script/devnet/setup-and-test.sh
 * Or standalone: PAYLOAD_ID=423 bun script/devnet/smoke-test-v4.ts
 */
import "dotenv/config";
import { eventDb } from "@aave-dao/aave-helpers-js";
import { getAddressBookReferences } from "@aave-dao/aave-address-book/utils";
import {
  tenderly_simVnet,
  tenderly_getVnet,
  IPayloadsController_ABI,
  getPayloadStorageOverrides,
} from "@bgd-labs/toolbox";
import { renderTenderlyReport } from "../../src/tenderly-tooling/tenderly-report";
import { getMdContractName } from "../../src/tenderly-tooling/utils";
import {
  createPublicClient,
  http,
  encodeFunctionData,
  type Address,
} from "viem";
import { mainnet } from "viem/chains";
import { writeFileSync, mkdirSync, existsSync } from "fs";

const VNET_ID = "9aaf08fb-074d-4693-ab7d-ff12b0f68dc7";
const PC: Address = "0xdAbad81aF85554E9ae636395611C58F7eC1aAEc5";
const PAYLOAD_ID = Number(process.env.PAYLOAD_ID || "421");
const EOA = "0xD73a92Be73EfbFcF3854433A5FcbAbF9c1316073";

const tenderlyConfig = {
  projectSlug: process.env.TENDERLY_PROJECT_SLUG!,
  accountSlug: process.env.TENDERLY_ACCOUNT!,
  accessToken: process.env.TENDERLY_ACCESS_TOKEN!,
};

// Fetch admin RPC from Tenderly API, or use DEVNET_RPC if set
async function getAdminRpc(): Promise<string> {
  if (process.env.DEVNET_RPC) return process.env.DEVNET_RPC;
  const vnetInfo = await (await fetch(
    `https://api.tenderly.co/api/v1/account/${tenderlyConfig.accountSlug}/project/${tenderlyConfig.projectSlug}/vnets/${VNET_ID}`,
    { headers: { "X-Access-Key": tenderlyConfig.accessToken } },
  )).json();
  const adminRpc = vnetInfo.rpcs?.find((r: any) => r.name === "Admin RPC")?.url;
  if (!adminRpc) throw new Error("Could not fetch admin RPC for VNet " + VNET_ID);
  return adminRpc;
}

const DEVNET_RPC = await getAdminRpc();

const client = createPublicClient({
  chain: mainnet,
  transport: http(DEVNET_RPC),
});

function flagAsKnown(value: string, reference: string) {
  return `${value} [:ghost:](https://github.com/aave-dao/aave-address-book "${reference}")`;
}

async function main() {
  console.log(`Payload: ${PAYLOAD_ID}`);
  console.log(`eventDb: ${eventDb.length} events\n`);

  // Get storage override to make payload executable (Created → Queued)
  const overrides = await getPayloadStorageOverrides(client as any, PC, PAYLOAD_ID);

  // Simulate executePayload against the VNet
  console.log("Simulating...");
  const simResult = await tenderly_simVnet(VNET_ID, tenderlyConfig, {
    network_id: "1",
    from: EOA,
    to: PC,
    input: encodeFunctionData({
      abi: IPayloadsController_ABI,
      functionName: "executePayload",
      args: [PAYLOAD_ID],
    }),
    gas_limit: 16_000_000,
    gas_price: "0",
    value: "0",
    save: true,
    save_if_fails: true,
    state_objects: {
      [PC]: {
        storage: Object.fromEntries(overrides.map((o) => [o.slot, o.value])),
      },
    },
  });

  if (!simResult?.transaction) {
    console.error("Simulation failed:", JSON.stringify(simResult, null, 2));
    process.exit(1);
  }

  const status = simResult.simulation?.status;
  console.log(`Status: ${status ? "success" : "reverted: " + simResult.transaction.error_message}`);
  console.log(`Events: ${simResult.transaction?.transaction_info?.logs?.length || 0}\n`);

  // Render report
  const payload = await client.readContract({
    address: PC,
    abi: IPayloadsController_ABI,
    functionName: "getPayloadById",
    args: [PAYLOAD_ID],
  }) as any;

  const { report } = await renderTenderlyReport({
    payloadId: PAYLOAD_ID,
    payload: {
      creator: payload.creator || EOA,
      maximumAccessLevelRequired: payload.maximumAccessLevelRequired || 1,
      state: payload.state || 1,
      actions: payload.actions || [],
      createdAt: Number(payload.createdAt) || 0,
      queuedAt: Number(payload.queuedAt) || 0,
      executedAt: Number(payload.executedAt) || 0,
      delay: Number(payload.delay) || 0,
      gracePeriod: Number(payload.gracePeriod) || 0,
      expirationTime: Number(payload.expirationTime) || 0,
      cancelledAt: Number(payload.cancelledAt) || 0,
    },
    onchainLogs: {
      createdLog: { transactionHash: "0x00" as any, blockNumber: 0 },
    },
    sim: simResult,
    client: client as any,
    config: { etherscanApiKey: process.env.ETHERSCAN_API_KEY || "" },
    eventCache: eventDb as any,
    getContractName: (sim, address) => {
      const refs = getAddressBookReferences(address, Number(sim.simulation.network_id));
      if (refs.length > 0) return flagAsKnown(getMdContractName(sim.contracts, address), refs[0]);
      return getMdContractName(sim.contracts, address);
    },
  });

  console.log(report);

  if (!existsSync("./reports")) mkdirSync("./reports", { recursive: true });
  writeFileSync("./reports/v4-smoke-test.md", report);
  console.log("Written to reports/v4-smoke-test.md");
}

main().catch(console.error);
