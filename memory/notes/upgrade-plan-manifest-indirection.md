---
title: Upgrade plans select binaries through URL or inline manifests
type: module
scope: "{proposals,releases}/**/*.json"
confidence: 0.98
sources: [65, 66]
updated: 2027-01-01
---
A plan name such as `v25` identifies the upgrade, not the full binary release version; inspect `plan.info` to determine binary selection.
Historical plans such as `048-upgrade-v25.json` and `054-upgrade-v28.json` use `main/releases/vN.json` URLs, currently selecting v25.0.1 and v28.1.0 respectively.
Those URLs reference mutable `main`: replacing their manifests changes what the historical plans resolve to.
PR #65 conditions historical binary replacements on a genesis replay covering the version's entire height range without AppHash or consensus failure; versions still under replay retain their existing binaries.
By contrast, `069-upgrade-v35.json` and `070-upgrade-v35.json` embed a JSON-encoded `binaries` object directly in `plan.info`; their four URLs and checksums match `releases/v35.json`.
For inline plans, changing the separate release manifest does not change the proposal's embedded binary selection or require that manifest to be merged before submission; PR #66 uses this same format.
Review the actual `info` representation before assessing merge dependencies or historical replacement effects, and compare inline URLs/checksums with the companion manifest when both are supplied.
