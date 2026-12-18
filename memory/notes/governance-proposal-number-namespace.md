---
title: Upgrade proposal numbers share the governance proposal namespace
type: gotcha
scope: "scripts/*.sh"
confidence: 0.99
sources: [57, 58]
updated: 2026-12-18
---
New upgrade proposal numbers must account for non-upgrade governance proposals, not just previous upgrades.
The checkout contains `067-upgrade-v34.json` followed by `068-store-one-way-swap-contract.json`; an upgrade-only scan therefore selects an already occupied prefix, 068.
`scripts/create-release-pr.sh:125-137` still scans only three-digit `*-upgrade-vN.json` names and checks only the exact new upgrade filename, so its collision loop does not protect against another proposal type.
`determine_file_paths` in `scripts/orchestrate-release.sh` duplicates the upgrade-only calculation for its fallback path.
Review numbering changes across both callers; include all numeric proposal prefixes (legacy names also use underscores) and the latest chain proposal ID when allocating a new number.
PR #58 proposes the shared allocator and warning-backed file-only fallback; that helper is not yet present in this checkout.
