---
title: Governance-gated code uploads are distinct from open instantiation
type: module
scope: "proposals/*.json"
confidence: 0.98
sources: [47]
updated: 2026-12-04
---
The repository separates permission to upload CosmWasm code from permission to instantiate stored code.
Proposal 010 sets `code_upload_access.permission` to `Nobody`, while leaving `instantiate_default_permission` as `Everybody`; its summary explicitly requires governance consensus for uploads.
Proposals 061 and 068 use `MsgStoreCode` with sender `xion10d07y265gmmuvt4z0w9aw880jnsr700jctf8qc` (the authority in proposal 010), yet explicitly set `instantiate_permission.permission` to `Everybody`.
Open instantiation in a store-code proposal therefore does not undo the governance upload gate. Review these permissions separately.
