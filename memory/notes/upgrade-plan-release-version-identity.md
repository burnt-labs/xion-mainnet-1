---
title: Upgrade plan identity is distinct from the binary patch version
type: module
scope: "{proposals,releases,release_notes}/**"
confidence: 0.97
sources: [44]
updated: 2026-11-30
---
An upgrade plan's name and release-manifest filename identify the upgrade handler, not an exact binary patch version.
`proposals/065-upgrade-v33.json` names the plan `v33` and points to `main/releases/v33.json`, while that manifest contains `v33.0.1` binary URLs.
`release_notes/v33.md` also specifies the Cosmovisor installation path as `upgrades/v33/bin/xiond`.
PR #44 extends this same mapping to the optional v33.0.2 patch without a new governance proposal.
When reviewing a patch-only manifest update, preserve the handler name and manifest path; compare the binary URLs and checksums to the intended patch rather than requiring a new plan for every binary version.
