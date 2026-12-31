---
title: Upgrade plan names identify mutable binary manifests, not exact binary versions
type: module
scope: "{proposals,releases}/**/*.json"
confidence: 0.97
sources: [65]
updated: 2026-12-31
---
Upgrade plans reference `main/releases/vN.json` through `plan.info`; the plan name need not match the full binary release version.
For example, `048-upgrade-v25.json` names `v25`, while its manifest currently selects v25.0.1; `054-upgrade-v28.json` similarly names `v28` but selects v28.1.0.
These URLs reference mutable `main`, not a commit-pinned copy: replacing an old manifest changes what that historical plan resolves to.
PR #65 makes historical binary replacements conditional on a genesis replay covering the version's entire height range without AppHash or consensus failure; versions still under replay retain their existing binaries.
Review historical manifest updates as replay-sensitive binary replacements, not as new governance plan names or a requirement to make every version use the newest patch.
