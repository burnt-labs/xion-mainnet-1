# xion-mainnet-1 — AGENTS.md

Configuration, release notes, and upgrade tooling for the Xion mainnet (`xion-mainnet-1`).

## Repository Structure

```
config/           # Node configuration files (app.toml, config.toml, genesis.json)
proposals/        # On-chain governance proposal JSON files
release_notes/    # Per-version release notes (v*.md) and upgrade_path.md
releases/         # Cosmovisor upgrade binary JSON files (v*.json)
scripts/          # Release orchestration scripts
```

## GitHub Workflows

### `create-release.yml`

**Triggered by:**
- `workflow_call` from **`burnt-labs/xion`** `release-downstream.yaml` — fires on every **stable** (non-rc) xion release
- `workflow_dispatch` — manual trigger with inputs: `release_tag`, `deposit`, `expedited`

**What it does:**
- Runs `./scripts/orchestrate-release.sh` to create a governance upgrade proposal PR

## Upstream Triggers

| Source | Workflow | Condition |
|--------|----------|-----------|
| `burnt-labs/xion` | `release-downstream.yaml` | Stable release published (tag without `-rc`) |

## Downstream Triggers

None — this repo does not trigger other repos.

## Release Files

When a new xion version is released:
1. Add `releases/v<MAJOR>.json` with binary URLs + sha256 checksums
2. Add `release_notes/v<MAJOR>.md` with upgrade details
3. Update `release_notes/upgrade_path.md` with the new entry

Upgrade heights are always a multiple of 1000 (`plan.height % 1000 == 0`). Estimate the height for the target time from the live tip and recent block times, then round to the nearest multiple of 1000 and restate the expected time from the rounded height. `scripts/orchestrate-release.sh` already rounds; a hand-made proposal must too.

Binary JSON format:
```json
{
  "binaries": {
    "darwin/amd64": "https://github.com/burnt-labs/xion/releases/download/vX.Y.Z/xiond_X.Y.Z_darwin_amd64.tar.gz?checksum=sha256:<hash>",
    "darwin/arm64": "...",
    "linux/amd64": "...",
    "linux/arm64": "..."
  }
}
```

## Secrets Required

| Secret | Purpose |
|--------|---------|
| `BURNT_CLAUDE_API_KEY` | Claude Code orchestration |
| `GITHUB_TOKEN` | PR creation |

## Learned rules

<!-- tribunal:learned-rules:start -->

- Set the embedded `MsgStoreCode.sender` in contract-upload governance proposals to the governance module address `xion10d07y265gmmuvt4z0w9aw880jnsr700jctf8qc`, not the wallet submitting the proposal.
- Number each new proposal one above the larger of the highest numeric prefix across all proposal JSON files (including non-upgrade proposals and legacy underscore-separated names) and the latest on-chain proposal ID; do not derive it from upgrade files alone.
- Run `bash scripts/tests/release-notes-test.sh` and `bash scripts/tests/proposal-number-test.sh` when changing release orchestration scripts, and run `bash -n` on the scripts checked by `.github/workflows/release-notes-tests.yml`.

- Tribunal's data for this repository (review guidance, memory notes and feedback records) is kept at https://github.com/burnt-labs/xion-mainnet-1/tree/tribunal/data; what is kept and who can read it: https://github.com/burnt-labs/tribunal/blob/main/docs/data-policy.md. It is private: ask a Tribunal maintainer for read access.

<!-- tribunal:learned-rules:end -->
