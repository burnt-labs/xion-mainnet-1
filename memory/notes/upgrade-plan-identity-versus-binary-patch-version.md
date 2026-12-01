---
title: Upgrade plan identity is distinct from the manifest's binary patch version
type: module
scope: "{proposals/*-upgrade-*.json,releases/*.json,release_notes/*.md}"
confidence: 0.98
sources: [44]
updated: 2026-12-01
---
A major-version upgrade plan can retain its identity while its release manifest advances to a compatible optional patch binary.
Proposal 065 names `v33`, links `releases/v33.json`, and records the original v33.0.1 release in its summary; the manifest now supplies v33.0.2 binaries for all four platforms.
`release_notes/v33.md` likewise describes the original upgrade and uses `upgrades/v33/bin/xiond` as the Cosmovisor location.
PR #44 deliberately updated only the manifest for the optional patch, without a new governance proposal.
Review patch-manifest updates for asset/checksum consistency; a differing historical proposal version alone does not require renaming the plan or rewriting the proposal.
