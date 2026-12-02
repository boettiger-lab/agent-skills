---
name: nrp-s3
description: >-
  Reading and writing the lab's data on NRP's Ceph S3 (s3-west rook storage). Use when
  pointing a pod, DuckDB, GDAL or rclone at an NRP bucket, choosing between the internal
  and public endpoint, wiring S3 credentials into a pod, or debugging 503 SlowDown,
  virtual-host URL failures or private-bucket access. For endpoints in other regions and
  general NRP storage, read NRP's `nrp` skill (references/storage.md).
license: Apache-2.0
metadata:
  author: boettiger-lab
  version: "2.0"
---

# NRP S3

The lab's buckets live on NRP's s3-west rook storage. NRP's `nrp` skill
(`references/storage.md`) lists every region's endpoints, where keys come from
(https://nrp.ai/s3token/) and the AWS CLI's failure on uploads above ~80 MB. This skill adds
the lab's practice.

## Endpoints

| Where the client runs | Endpoint | TLS |
|---|---|---|
| Inside an NRP pod | `rook-ceph-rgw-nautiluss3.rook` | plain HTTP |
| Outside the cluster, browsers, public URLs | `s3-west.nrp-nautilus.io` | HTTPS |

- **Use the internal endpoint for heavy work inside the cluster.** The public endpoint
  throttles parallel reads with 503 SlowDown; the internal one spreads them across storage
  servers.
- **Exception:** MCP servers in `schmidtdse` use the public endpoint, because their own
  egress policies allow only public IPs (see `nrp-kubernetes`, references/namespaces.md).
- **Always path-style.** `https://s3-west.nrp-nautilus.io/<bucket>/<path>` works;
  `<bucket>.s3-west.nrp-nautilus.io` does not. rclone needs `provider = Other` (or `Ceph`)
  and `force_path_style = true`; DuckDB needs `URL_STYLE 'path'`; GDAL needs
  `AWS_VIRTUAL_HOSTING=FALSE`.
- **Public buckets read anonymously.** DuckDB works with an empty key and secret.

## Credentials

- **In pods:** the `aws` Secret (in `biodiversity` and `geo-workflows`) holds
  `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`. The `rclone-config` Secret exists only in
  `geo-workflows`. Pods read them by `secretKeyRef` or a volume mount, and add:
  ```yaml
  - {name: AWS_S3_ENDPOINT,     value: "rook-ceph-rgw-nautiluss3.rook"}
  - {name: AWS_HTTPS,           value: "false"}
  - {name: AWS_VIRTUAL_HOSTING, value: "FALSE"}
  ```
- **Locally:** the Jupyter pod holds no S3 write key, and that is deliberate. Dataset
  writes happen in publish jobs in the `geo-workflows` namespace (see the geo-workflows repo's AGENTS.md), which
  also create buckets and set their public policy and CORS.
- **Never print credentials.** Do not run `rclone config show` or `rclone config dump`,
  cat an rclone or AWS config, or echo a key. Credentials shown in a chat force key
  rotation. If a command needs a key, ask Carl to run it himself with the `!` prefix.

## Pitfalls

1. A virtual-hosted URL fails; use path-style.
2. Many parallel reads on the public endpoint return 503 SlowDown; run inside the cluster
   on the internal endpoint.
3. The internal endpoint is plain HTTP; set `AWS_HTTPS=false` or `USE_SSL false`.
4. New buckets are private until a publish job sets their policy.
5. Browser tools such as PMTiles need CORS on the bucket.
