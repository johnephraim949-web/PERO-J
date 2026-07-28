# Integration Tests — WASM Deploy via Stellar CLI

This directory contains integration test scaffolding for deploying the
`soroban-explorer-contract` WASM to a local Stellar sandbox or
`stellar-quickstart` network and invoking its functions via the CLI.

Unlike the in-process `soroban_sdk::Env` unit tests in `contracts/explorer/src/lib.rs`,
these tests exercise the full WASM execution path and can catch:

- Host function mismatches between the mock and the real WASM host
- TTL / ledger-bump behaviour that is not simulated by the mock
- XDR serialisation edge-cases that only appear in a real network environment

## Files

| File | Description |
|------|-------------|
| `deploy_and_invoke.sh` | Shell-based test: builds the WASM, deploys to the CLI sandbox, and calls `init`, `register_contract`, and `get_contract` via `stellar contract invoke`. |
| `integration_test.rs` | Rust-based test stub: documents the intended Rust-side integration test harness using `stellar` CLI subprocess calls. |

## Prerequisites

```
# Rust WASM target
rustup target add wasm32-unknown-unknown

# Stellar CLI (v21+)
cargo install --locked stellar-cli --features opt
```

## Running

```bash
# 1. Start a local quickstart node (Docker required)
docker run --rm -it \
  -p 8000:8000 \
  --name stellar \
  stellar/quickstart:testing \
  --local

# 2. Run the shell integration test
bash tests/integration/deploy_and_invoke.sh
```

> **Note:** These scripts are *not* run as part of `make test` (which only
> executes the fast in-process unit tests).  They require a live sandbox
> node and are intended for manual or CI matrix runs against a running
> `stellar-quickstart` container.
