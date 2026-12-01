---
title: Manually distributed upgrades can have empty release manifests
type: gotcha
scope: "{releases/v34.json,proposals/067-upgrade-v34.json}"
confidence: 0.99
sources: [45]
updated: 2026-12-01
---
An empty release manifest can deliberately accompany an upgrade whose binaries are distributed directly to validators.
`releases/v34.json` is `{}`; proposal 067 still points `plan.info` to it and explicitly says validators receive the binary directly from Burnt Labs.
Review this pair as a manual-distribution upgrade, not an accidentally omitted public binary map; do not invent public asset URLs to fill it.
This is a specific exception to the usual binary-map format, not evidence that empty manifests support automatic downloads.
