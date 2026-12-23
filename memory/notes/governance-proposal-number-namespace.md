---
title: Upgrade proposal numbers share the governance proposal namespace
type: gotcha
scope: "scripts/**/*.sh"
confidence: 0.99
sources: [57, 58, 62]
updated: 2026-12-23
---
New upgrade proposal numbers must account for non-upgrade governance proposals, not just previous upgrades.
`scripts/lib/proposal-number.sh` allocates one past the larger of all numeric proposal-file prefixes and the latest chain proposal ID; both `NNN-` and legacy `NNN_` prefixes count.
Both `create-release-pr.sh` and `determine_file_paths` in `orchestrate-release.sh` use this shared allocator when no upgrade file exists for the version.
An existing `*-upgrade-<version>.json` is reused instead, even if the chain has a higher ID.
Missing or unreadable chain data deliberately falls back to the file maximum with a warning on stderr.
The motivating collision was upgrade 068 versus `068-store-one-way-swap-contract.json`, following upgrade 067.
Review numbering changes across both callers; keep allocation regression cases distinct from existing-version reuse cases.
`scripts/tests/proposal-number-test.sh:249-255` derives the checkout's maximum prefix and uses absent version v999 so newly added proposals cannot silently turn allocation tests into reuse tests; CI runs this offline suite in `release-notes-tests.yml`.
