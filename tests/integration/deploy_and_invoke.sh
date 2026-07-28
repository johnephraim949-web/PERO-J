#!/usr/bin/env bash
# tests/integration/deploy_and_invoke.sh
#
# Integration test: build WASM, deploy to Stellar CLI sandbox, invoke
# contract functions, and verify expected output.
#
# Prerequisites
# -------------
#   rustup target add wasm32-unknown-unknown
#   cargo install --locked stellar-cli --features opt
#   A local Stellar sandbox node reachable at $STELLAR_RPC_URL
#     (default: http://localhost:8000/soroban/rpc)
#
# Usage
# -----
#   bash tests/integration/deploy_and_invoke.sh
#
# NOTE: This script is intentionally NOT wired into `make test`.
#       It is designed for manual or CI runs against a live sandbox node.
#       Do NOT edit this script to add `set -e` guards that would cause
#       the standard unit-test suite to fail if no sandbox is available.
#
# Exit codes
# ----------
#   0  all assertions passed
#   1  a required command is missing or an assertion failed

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
STELLAR_RPC_URL="${STELLAR_RPC_URL:-http://localhost:8000/soroban/rpc}"
STELLAR_NETWORK_PASSPHRASE="${STELLAR_NETWORK_PASSPHRASE:-Standalone Network ; February 2017}"
SOURCE_ACCOUNT="${SOURCE_ACCOUNT:-test}"          # pre-funded account alias in the sandbox
WASM_PATH="target/wasm32-unknown-unknown/release/soroban_explorer_contract.wasm"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
pass() { echo "  ✔  $1"; }
fail() { echo "  ✘  $1" >&2; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

# ---------------------------------------------------------------------------
# Step 0 — dependency check
# ---------------------------------------------------------------------------
echo "==> Checking prerequisites …"
require_cmd stellar
require_cmd cargo

# ---------------------------------------------------------------------------
# Step 1 — build the WASM (release profile, no_std)
# ---------------------------------------------------------------------------
echo "==> Building WASM …"
(
  cd "$REPO_ROOT"
  cargo build \
    --manifest-path contracts/explorer/Cargo.toml \
    --target wasm32-unknown-unknown \
    --release \
    --quiet
) || fail "WASM build failed"
pass "WASM built at $WASM_PATH"

# ---------------------------------------------------------------------------
# Step 2 — deploy the contract to the sandbox
# ---------------------------------------------------------------------------
echo "==> Deploying contract …"
CONTRACT_ID=$(
  stellar contract deploy \
    --wasm "$REPO_ROOT/$WASM_PATH" \
    --source "$SOURCE_ACCOUNT" \
    --rpc-url "$STELLAR_RPC_URL" \
    --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
    2>/dev/null
) || fail "Contract deployment failed"
[ -n "$CONTRACT_ID" ] || fail "Empty contract ID returned by deploy"
pass "Deployed contract: $CONTRACT_ID"

# ---------------------------------------------------------------------------
# Step 3 — generate an admin keypair and fund it
# ---------------------------------------------------------------------------
echo "==> Generating admin account …"
ADMIN_SECRET=$(stellar keys generate --no-fund integration-test-admin --quiet 2>/dev/null; \
               stellar keys show integration-test-admin 2>/dev/null) || true

# Fall back: use the source account as admin in the sandbox
ADMIN_ADDRESS=$(
  stellar keys address "$SOURCE_ACCOUNT" \
    --rpc-url "$STELLAR_RPC_URL" \
    --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
    2>/dev/null
) || fail "Could not resolve admin address"
pass "Admin address: $ADMIN_ADDRESS"

# ---------------------------------------------------------------------------
# Step 4 — call init
# ---------------------------------------------------------------------------
echo "==> Calling init …"
stellar contract invoke \
  --id "$CONTRACT_ID" \
  --source "$SOURCE_ACCOUNT" \
  --rpc-url "$STELLAR_RPC_URL" \
  --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
  -- init \
  --admin "$ADMIN_ADDRESS" \
  >/dev/null || fail "init invocation failed"
pass "init succeeded"

# ---------------------------------------------------------------------------
# Step 5 — call register_contract with dummy metadata
# ---------------------------------------------------------------------------
echo "==> Calling register_contract …"
DUMMY_CONTRACT_ID="0101010101010101010101010101010101010101010101010101010101010101"
stellar contract invoke \
  --id "$CONTRACT_ID" \
  --source "$SOURCE_ACCOUNT" \
  --rpc-url "$STELLAR_RPC_URL" \
  --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
  -- register_contract \
  --caller "$ADMIN_ADDRESS" \
  --contract_id "$DUMMY_CONTRACT_ID" \
  --meta '{"name":"TestDEX","description":"Integration test contract","functions":[],"registered_by":"'"$ADMIN_ADDRESS"'"}' \
  >/dev/null || fail "register_contract invocation failed"
pass "register_contract succeeded"

# ---------------------------------------------------------------------------
# Step 6 — call get_contract and verify the name round-trips
# ---------------------------------------------------------------------------
echo "==> Calling get_contract …"
RESULT=$(
  stellar contract invoke \
    --id "$CONTRACT_ID" \
    --source "$SOURCE_ACCOUNT" \
    --rpc-url "$STELLAR_RPC_URL" \
    --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
    -- get_contract \
    --contract_id "$DUMMY_CONTRACT_ID" \
    2>/dev/null
) || fail "get_contract invocation failed"

echo "$RESULT" | grep -q "TestDEX" || fail "get_contract returned unexpected result: $RESULT"
pass "get_contract returned expected metadata (name=TestDEX)"

# ---------------------------------------------------------------------------
# Step 7 — call event_count and verify it starts at zero
# ---------------------------------------------------------------------------
echo "==> Calling event_count …"
COUNT=$(
  stellar contract invoke \
    --id "$CONTRACT_ID" \
    --source "$SOURCE_ACCOUNT" \
    --rpc-url "$STELLAR_RPC_URL" \
    --network-passphrase "$STELLAR_NETWORK_PASSPHRASE" \
    -- event_count \
    2>/dev/null
) || fail "event_count invocation failed"

[ "$COUNT" = "0" ] || fail "Expected event_count=0, got: $COUNT"
pass "event_count=0 as expected"

# ---------------------------------------------------------------------------
# All done
# ---------------------------------------------------------------------------
echo ""
echo "All integration assertions passed for contract $CONTRACT_ID"
