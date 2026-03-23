#!/usr/bin/env bash
# V4 Devnet: deploy test payload, register with governance, run seatbelt smoke test.
#
# Requires .env with: TENDERLY_ACCESS_TOKEN, TENDERLY_PROJECT_SLUG, TENDERLY_ACCOUNT
#
# Usage: ./script/devnet/setup-and-test.sh [sender_address]

set -euo pipefail
cd "$(dirname "$0")/../.."

source .env

# --- Fetch admin RPC from Tenderly API ---
VNET_ID="9aaf08fb-074d-4693-ab7d-ff12b0f68dc7"
echo "Fetching VNet RPC for ${VNET_ID}..."
DEVNET_RPC=$(curl -s -H "X-Access-Key: $TENDERLY_ACCESS_TOKEN" \
  "https://api.tenderly.co/api/v1/account/$TENDERLY_ACCOUNT/project/$TENDERLY_PROJECT_SLUG/vnets/$VNET_ID" | \
  sed -n 's/.*"name":"Admin RPC","url":"\([^"]*\)".*/\1/p')

if [ -z "$DEVNET_RPC" ]; then
  echo "ERROR: Could not fetch admin RPC for VNet $VNET_ID"
  exit 1
fi
echo "Admin RPC: ${DEVNET_RPC:0:60}..."
export DEVNET_RPC

SENDER="${1:-0xD73a92Be73EfbFcF3854433A5FcbAbF9c1316073}"
GATEWAY="0x3Aa4bDa69448AF53267aeA699F1F67b38A97C086"
EXECUTOR="0x5300A1a15135EA4dc7aD5a167152C01EFc9b192A"
PC="0xdAbad81aF85554E9ae636395611C58F7eC1aAEc5"

echo ""
echo "=== V4 Devnet Setup ==="
echo "Sender: $SENDER"
echo "Gateway: $GATEWAY"
echo ""

# --- Fund sender if needed ---
ETH_BAL=$(cast balance $SENDER --rpc-url $DEVNET_RPC 2>/dev/null)
if [ "$(echo "$ETH_BAL < 100000000000000000" | bc)" -eq 1 ]; then
  echo "Topping up ETH..."
  cast rpc --rpc-url $DEVNET_RPC tenderly_setBalance $SENDER 0xDE0B6B3A7640000 > /dev/null 2>&1
fi

# --- Set up Gateway ownership ---
OWNER=$(cast call $GATEWAY "owner()(address)" --rpc-url $DEVNET_RPC 2>/dev/null)
PENDING=$(cast call $GATEWAY "pendingOwner()(address)" --rpc-url $DEVNET_RPC 2>/dev/null)
echo "Gateway owner: $OWNER"
echo "Gateway pendingOwner: $PENDING"

if [ "$(echo "$PENDING" | tr '[:upper:]' '[:lower:]')" != "$(echo "$EXECUTOR" | tr '[:upper:]' '[:lower:]')" ]; then
  echo "Setting pendingOwner to Executor..."
  cast send --rpc-url $DEVNET_RPC --from "$OWNER" --unlocked \
    $GATEWAY "transferOwnership(address)" $EXECUTOR > /dev/null 2>&1
  echo "pendingOwner set to: $(cast call $GATEWAY 'pendingOwner()(address)' --rpc-url $DEVNET_RPC 2>/dev/null)"
fi

# --- Deploy V4TestPayload ---
echo ""
echo "Deploying V4TestPayload..."
BYTECODE=$(forge inspect "V4TestPayload" bytecode 2>/dev/null)
CONSTRUCTOR_ARG=$(cast abi-encode "f(address)" $GATEWAY 2>/dev/null)
DATA="${BYTECODE}${CONSTRUCTOR_ARG:2}"

TX_HASH=$(curl -s -X POST "$DEVNET_RPC" -H "Content-Type: application/json" \
  -d "{\"jsonrpc\":\"2.0\",\"method\":\"eth_sendTransaction\",\"params\":[{\"from\":\"$SENDER\",\"data\":\"$DATA\",\"gas\":\"0x1E8480\"}],\"id\":1}" | \
  sed 's/.*"result":"//;s/".*//')

PAYLOAD_ADDR=$(curl -s -X POST "$DEVNET_RPC" -H "Content-Type: application/json" \
  -d "{\"jsonrpc\":\"2.0\",\"method\":\"eth_getTransactionReceipt\",\"params\":[\"$TX_HASH\"],\"id\":1}" | \
  sed 's/.*"contractAddress":"//;s/".*//')

echo "Deployed at: $PAYLOAD_ADDR"

# Verify
CODE_LEN=$(cast code $PAYLOAD_ADDR --rpc-url $DEVNET_RPC 2>/dev/null | wc -c | tr -d ' ')
if [ "$CODE_LEN" -lt 10 ]; then
  echo "ERROR: Contract has no code. Deployment failed."
  exit 1
fi

# --- Register with PayloadsController ---
echo ""
echo "Registering payload..."
cast send --rpc-url $DEVNET_RPC --from $SENDER --unlocked \
  $PC \
  "createPayload((address,bool,uint8,uint256,string,bytes)[])" \
  "[(${PAYLOAD_ADDR},true,1,0,\"execute()\",0x)]" > /dev/null 2>&1

PAYLOAD_COUNT=$(cast call $PC "getPayloadsCount()(uint40)" --rpc-url $DEVNET_RPC 2>/dev/null)
PAYLOAD_ID=$((PAYLOAD_COUNT - 1))
echo "Payload ID: $PAYLOAD_ID"

# --- Run smoke test ---
echo ""
echo "=== Running smoke test ==="
PAYLOAD_ID=$PAYLOAD_ID bun script/devnet/smoke-test-v4.ts
