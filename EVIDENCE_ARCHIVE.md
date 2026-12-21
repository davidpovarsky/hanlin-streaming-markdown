# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `main` |
| Parent commit | `20a6794a85595a1265ed6e59f0f7fa787ab851e8` |
| Files offloaded | 1 (1,258 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-streaming-markdown/main/evidence-delta.tar.zst` |
| Archive SHA256 | `1debfefc2c0dcffdfb01fad95f360c070f15c43e2207b922419428dfc52755b7` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/hanlin-streaming-markdown/main/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 20a6794a85595a1265ed6e59f0f7fa787ab851e8 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/hanlin-streaming-markdown/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
