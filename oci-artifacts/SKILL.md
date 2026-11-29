---
name: oci-artifacts
description: Use when storing, versioning, or sharing large files alongside a GitHub repo — model checkpoints, datasets, build artifacts, binaries, fixtures — and you want collaborators to use their GitHub access rather than separate cloud credentials. Covers ghcr.io, oras CLI, content-addressing, public/private access, and the tradeoffs vs git-lfs, S3 buckets, and GitHub Releases.
---

# OCI Artifacts for Code-Adjacent Data

## Overview

OCI registries (like `ghcr.io`) were built for container images but the OCI artifact spec generalizes them to **any** file set. You can push arbitrary files as versioned, content-addressed, deduplicated artifacts. The access unit is a *package* tied to a GitHub org, so collaborators authenticate with their existing GitHub access — no separate bucket credentials to distribute.

Core properties worth knowing:

- **Content-addressed.** Every blob is identified by its `sha256:<digest>`. Pinning `pkg@sha256:...` gives immutable byte-for-byte guarantees; tags (`:v1.2.3`, `:latest`) are mutable labels on top.
- **Metadata-rich.** Artifacts carry annotations (source repo, description, labels) and can be signed (cosign/sigstore) and referred-to (SBOMs, attestations).
- **Free and scales.** Public packages on ghcr.io have no storage or bandwidth caps. Layers up to ~10GB each.
- **Access follows the code.** Linking a package to a source repo (via the `org.opencontainers.image.source` annotation) lets visibility inherit from the repo; in Actions, `GITHUB_TOKEN` gets scoped read access to packages in the same org for free.

## When to use

Good fit:

- **Model checkpoints / training artifacts** tied to code in the repo
- **Test fixtures or reference datasets** that need to travel with a repo version
- **Build outputs / compiled binaries** distributed to collaborators
- **Dataset snapshots pinned to a paper** (cite by digest for reproducibility)
- **Private artifacts inside a GitHub org** (the ergonomic sweet spot — no cred distribution)

Bad fit (reach for a bucket or GitHub Releases instead):

- **Browser-embedded media** (`<img>`, `<video>`, CSS `background-image`) — registries don't serve blobs without an `Authorization` header (see Workarounds below)
- **Cloud-optimized geospatial** (COG, GeoParquet, PMTiles) — tooling (GDAL, DuckDB, maplibre) assumes S3-style byte-range reads
- **Anonymous CDN-backed serving** — no native CDN story for ghcr blobs

## Why not git-lfs

GitHub's free LFS quota is 1 GB of storage and bandwidth a month, forks do not inherit it,
and a file added before LFS is enabled lands in history for good. Commit small files that
rarely change directly; use an OCI artifact for the rest.

## How

### Install `oras`

```bash
# see github.com/oras-project/oras/releases for current version
curl -sSL -o /tmp/oras.tar.gz \
  https://github.com/oras-project/oras/releases/download/v1.4.0/oras_1.4.0_linux_amd64.tar.gz
tar -xzf /tmp/oras.tar.gz -C ~/.local/bin/ oras
chmod +x ~/.local/bin/oras
```

### Auth (once per machine)

```bash
# Local: reuse your gh token (needs write:packages scope to push)
gh auth refresh -h github.com -s write:packages
gh auth token | oras login ghcr.io -u <your-gh-username> --password-stdin
```

In GitHub Actions, `GITHUB_TOKEN` already works — no extra setup:

```yaml
- run: echo "${{ secrets.GITHUB_TOKEN }}" | oras login ghcr.io -u $GITHUB_ACTOR --password-stdin
```

### Push

```bash
oras push ghcr.io/<org>/<pkg>:<tag> \
  --artifact-type application/vnd.<yourthing> \
  --annotation "org.opencontainers.image.source=https://github.com/<org>/<repo>" \
  --annotation "org.opencontainers.image.description=<what this is>" \
  path/to/file.ext:<mime-type>
```

The `source` annotation auto-links the package to the repo; visibility can then be set to inherit from the repo. Multiple files go in one artifact by adding more `path:mime` pairs — they're pulled atomically as a unit.

### Pull

```bash
oras pull ghcr.io/<org>/<pkg>:<tag> -o ./outdir
# or pin by digest for immutability:
oras pull ghcr.io/<org>/<pkg>@sha256:<digest> -o ./outdir
```

### Inspect

```bash
oras manifest fetch ghcr.io/<org>/<pkg>:<tag>          # full manifest (JSON)
oras repo tags ghcr.io/<org>/<pkg>                     # list tags
oras discover ghcr.io/<org>/<pkg>:<tag>                # referrers (signatures, SBOMs, etc.)
```

## Public vs private

**Private.** New packages default to private/internal. When the package is linked to a source repo (via the `source` annotation), flip on "Inherit access from source repository" in package settings — that's the ergonomic win. In Actions, `GITHUB_TOKEN` reads them automatically. Collaborators with repo access can pull with their own `gh auth token`; no shared secrets.

**Public.** After the first push, open
`https://github.com/orgs/<org>/packages/container/<pkg>/settings` and flip visibility to **Public**. GitHub has no REST API for this one-time step (PATCH to `/orgs/<org>/packages/...` returns 404). Once public, anyone can pull anonymously.

## Anonymous access (public packages)

Once a package is public, any blob is reachable by digest with a dummy bearer token:

```bash
curl -fL --header "Authorization: Bearer QQ==" \
  "https://ghcr.io/v2/<org>/<pkg>/blobs/sha256:<digest>" -o out.bin
```

The manifest (which lists the blobs that make up a tag) is at
`https://ghcr.io/v2/<org>/<pkg>/manifests/<tag>` — same dummy-bearer trick.

`QQ==` is base64 of `A`; ghcr accepts any non-empty token for public-package reads.

## Content-addressing and its limit

The nice property: given `sha256:<digest>` for a public blob, `curl` gets you the exact bytes. Good for reproducibility — you can hardcode digests in scripts, lockfiles, or paper recipes.

The limit: addressing is **not globally content-addressable**. You still need the `<org>/<pkg>` prefix in the URL to resolve a digest, unlike IPFS/content-addressed networks where the hash alone is sufficient. Blobs are deduplicated *within* a package, not across the registry. Plan your package boundaries accordingly.

## Browser embedding

Browsers do not send an `Authorization` header for `<img>`, `<video>` or CSS backgrounds, so
bare ghcr blob URLs return 401 in a page. Either pull the artifact into the site at deploy
time, fetch it in JavaScript with the `QQ==` header, or put a small proxy in front. If
browser embedding is the main use, use a bucket instead.

## When to reach for something else

| Workload | Better choice |
|----------|---------------|
| Embedded media in a public webpage | S3-style bucket |
| Cloud-optimized geospatial (COG/GeoParquet/PMTiles) | S3-style bucket (ecosystem assumes it) |
| Frozen dataset snapshot with DOI for citation | Zenodo (OCI artifact alongside is fine) |
| Anonymous CDN-backed serving | GitHub Releases (2GB/file cap) or S3 + CDN |
| "These N files as one atomic version, pinned by hash" | **OCI artifact** |
| Private artifact shared across a GitHub org | **OCI artifact** |

## Common mistakes

- Forgetting the `org.opencontainers.image.source` annotation, so the package cannot inherit
  the repo's visibility.
- Using `:latest` in reproducibility recipes instead of a digest.
