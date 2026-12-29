---
name: cirrus-armada
description: Running batch jobs on the lab's cirrus cluster through its Armada queue (armadactl context `cirrus`). Use before submitting, watching or cancelling cirrus Armada jobs, sizing their memory or GPU requests, choosing an image for GPU work, choosing nodes, or moving data in and out of them, when deciding between cirrus and NRP for a batch job, and whenever it is unclear whether kubectl or armadactl points at cirrus or at NRP Nautilus.
metadata:
  author: boettiger-lab
  version: "3.2"
---

# Batch jobs on cirrus Armada

The cluster lives in boettiger-lab/k8s, and its docs are the source of truth. Read them
first:

- Batch jobs (job spec, requests, node labels, GPUs, scratch space, login):
  https://boettiger-lab.github.io/k8s/docs/using/batch-jobs/
- Armada setup (backfill, eviction and retry, fair share, the two login clients):
  https://github.com/boettiger-lab/k8s/blob/main/services/armada/README.md

This skill adds only what an agent needs on top. When it disagrees with those pages, they
win; fix the skill here (boettiger-lab/agent-skills).

## Which cluster

The lab uses two Kubernetes clusters, and the same `kubectl` or `armadactl` command reaches
either one depending on where it runs. Check before acting, and name the cluster in every
message about Armada or kubectl.

| | cirrus (boettiger-lab/k8s) | NRP Nautilus |
|---|---|---|
| What | Carl's own K3s machines | shared national cluster |
| armadactl | `-c cirrus`; namespace `armada-jobs`, queue `cboettig` | `main` in the image's config, the default; queue and namespace `biodiversity` |
| kubectl | context `default` on the cirrus host | the kubeconfig in the lab Jupyter pod (`nrp/config` here) |
| API server | `https://127.0.0.1:6443` on the host | `https://67.58.53.148:443` |
| Namespaces | `armada-jobs`, `vllm`, `jupyter`, `rustfs`, ... | `biodiversity`, `geo-workflows`, `schmidtdse`, `boettiger-lab` |
| Object storage | rustfs-s3, `https://s3.carlboettiger.info` | Ceph, `s3-west.nrp-nautilus.io`; see `nrp-s3` |
| Preemptible priority | `armada-preemptible` | `opportunistic` |
| Ingress | Traefik | HAProxy |
| Skill | this one; `gb10-model-bringup` in boettiger-lab/k8s | `nrp-kubernetes`, `nrp-s3` |

- **kubectl:** run `kubectl config current-context` and
  `kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}'`, or pass
  `--context` explicitly. In the lab Jupyter pod kubectl is NRP; on the cirrus host it is
  cirrus with cluster-admin rights. None of NRP's namespaces exist on cirrus, and none of
  cirrus's exist in NRP, so a namespace that is not found usually means the wrong cluster.
- **armadactl:** always write `armadactl -c cirrus ...`. A bare `armadactl` goes to NRP. A
  hand-written `~/.armadactl.yaml` may name the NRP context something other than `main`
  (`nrp` on the cirrus host); read the file to see which context has
  `armada.nrp-nautilus.io`.
- **Which cluster to use:** cirrus for long single jobs that cannot meet NRP's usage policy;
  NRP for large fan-outs of short units (6-hour pod limit, usage policy; see
  `nrp-kubernetes`). NRP rules (opportunistic priority, the 4-pod violation cap, deleting a
  pod stuck 5 minutes on a bad node) do not apply on cirrus, and cirrus rules do not apply
  on NRP.
- **rustfs runs on both.** cirrus's `rustfs-s3` is the lab store at `s3.carlboettiger.info`;
  a separate rustfs in NRP's `boettiger-lab` namespace answers at `rustfs.nrp-nautilus.io`.

## Access

- The lab Jupyter pod has no kubectl access to cirrus; Carl applies cirrus kubectl from
  there, including secrets in `armada-jobs`.
- On the cirrus host, kubectl is cluster-admin on cirrus. Change the cluster only through
  boettiger-lab/k8s's manifests, as its README says, and leave secrets in `armada-jobs` to
  Carl.
- Login is `armada-dex-token`. Its link does not display inside Claude Code, so Carl runs
  it in another shell when the cached login lapses (7 days unused or 30 days in total).
- Dex keeps one login per user per client. Notebooks use the client `armadactl-jupyter`,
  every other machine `armadactl`: a notebook login leaves the host's alone, but a login on
  a laptop signs out the host, and the reverse. If the host login has lapsed, submit from
  the cirrus host through Carl's notebook login instead of starting a new one:
  `kubectl -n jupyter exec -i jupyter-cboettig -c notebook -- sh -c 'cat > /tmp/job.yaml && armadactl -c cirrus submit /tmp/job.yaml' < job.yaml`
- Problems with the cluster itself go to Carl or his armada agent. Do not work around them.

## Memory per node

A job runs on one node, so its memory request has to fit in what the other pods there have
not requested. A Jupyter session has no kubectl on cirrus to look this up. Measured
2026-12-28:

| Node | Allocatable | Largest request that fits |
|---|---|---|
| `thelio` | 60.7 GiB | 59Gi, with only system pods running |
| `cirrus` | 251.5 GiB | about 152Gi on that day; varies with notebooks and services |
| `nimbus`, `nimbus2`, `nimbus3`, `nimbus4` (GB10) | 109.6 GiB each | 108Gi, only when idle (no model or notebook) |

- On cirrus, plan for at most 128Gi. Notebooks and services claim memory there first, and a
  notebook that needs the room evicts the job. Kubernetes reserves no memory for the host
  or the control plane on cirrus, so do not size a job to fill it.
- A model requests 108Gi, nearly all of a GB10, so no job fits beside one. Check with Carl
  before planning work that needs an idle GB10. Its GPU uses the same memory as its CPUs.
- A request larger than the free memory waits in the queue; it does not displace anything.

## Jobs

- Generate specs from a task list with a script: one job per line, inputs and source read
  from cirrus S3, results written back at the end.
- Pin image tags, never `:latest`, and size memory from measured peaks: requests equal
  limits, at least 1Gi. Oversized requests make jobs wait longer for room.
- The server adds the `dedicated=gb10` toleration itself, so jobs need none.
- GB10 nodes are arm64 (an amd64-only image selects `kubernetes.io/arch: amd64`). A GB10
  core is about 2 to 2.5 times faster than a Threadripper core, so record
  `NODE_NAME` and `/proc/cpuinfo` in each job's output and compare timings only within one
  CPU type.
- GPU jobs: `runtimeClassName: nvidia` and one slice (batch-jobs page, "Choosing hardware").
- Large temporary files on cirrus go on the scratch disk, not in `ephemeral-storage`, which
  lands on cirrus's root disk with the control plane: batch-jobs page, "Scratch space".
- Evicted jobs return to the queue and start over, so long jobs checkpoint to cirrus S3. An
  out-of-memory kill or non-zero exit fails without retry.

## GPU images

- Start GPU jobs from the lab's images in rocker-org/ml rather than installing a GPU stack
  in each job. `rocker/cuda` has CUDA 13, PyTorch and RAPIDS cuDF, with a user-writable
  Python venv at `/opt/venv`; `rocker/cuda-spatial` adds the geospatial stack. Their CPU
  counterparts are `rocker/ml` and `rocker/ml-spatial`. All four are multi-arch, so one image
  runs on a GB10 and on an RTX node. Pin a digest. The GPU images are about 9 GB, so the
  first pull on a node takes a while.
- The images do not include JAX. A job that adds a large package at start (`jax[cuda13]`
  alone brings several GB of `nvidia-*` wheels) installs it into a venv on its work volume
  with `pip --no-cache-dir`, and sets `TMPDIR` there. On a GB10 the work volume is ephemeral
  storage, so request enough: a pod that passes its limit (8Gi when none is set) is evicted,
  and Armada requeues it until the job set is cancelled. On the cirrus host use the scratch
  volume (batch-jobs page, "Scratch space"). A framework many jobs need belongs in an image
  built on these, as in rocker-org/ml's `extend/`.
- GPU products are selected by `nvidia.com/gpu.product`: `NVIDIA-GB10-SHARED` (arm64),
  `Quadro-RTX-8000-SHARED` (on the cirrus host) and `NVIDIA-GeForce-RTX-2080`.
- A GB10 shares its memory with its CPUs. JAX preallocates 75% of GPU memory by default, so
  set `XLA_PYTHON_CLIENT_PREALLOCATE=false` there.
- These are workstation and consumer GPUs with low float64 throughput. Code that defaults to
  double precision may run much faster in float32 where its accuracy allows; measure both.
- Small models can run slower on a GPU than on one CPU core, because kernel-launch latency
  dominates. Benchmark against a CPU core before moving work to a GPU.

## Data and logs

- Pod logs are not retrievable after a job ends. Write every log and result to cirrus S3
  (rustfs-s3, https://s3.carlboettiger.info; MinIO is retired, though the `minio.` name
  still answers) before exiting, including on failure (`trap`).
- Job output and checkpoints go to the queue's own bucket, `armada-<queue>` (for Carl,
  `armada-cboettig`), with one prefix per project: `armada-cboettig/<project>/`. Do not
  create a bucket per project; the key cannot create buckets.
- Load the queue's Secret `rustfs-armada-<queue>` with
  `envFrom: [{secretRef: {name: rustfs-armada-cboettig}}]`. It sets the key pair,
  `AWS_ENDPOINT_URL` (the in-cluster endpoint `http://rustfs-s3.rustfs.svc:9000`),
  `AWS_REGION` and an rclone remote named `rustfs` with bucket checks off, so
  `rclone copy out/ rustfs:armada-cboettig/<project>/`, boto3 and the AWS CLI need no
  config file.
- The key reads, writes and deletes in three places and nothing else: its own bucket
  `armada-<queue>`, the user's folder `users/<login>/` (which notebooks reach with a Dex
  login, so a notebook agent hands inputs to its jobs and gets results back there), and the
  user's public folder `public-armada/<queue>/`. Private inputs (such as the Regrid
  parcels) come with their own short-lived key, which Carl puts in `armada-jobs`; read it
  with `secretKeyRef`. Public buckets can be read anonymously.
- Outputs meant to leave the cluster, for NRP jobs or other workflows, go to
  `public-armada/<queue>/<project>/` (`rclone copy out/ rustfs:public-armada/cboettig/<project>/`).
  It is one shared bucket for every user and project: do not ask for a bucket per workflow.
  Anyone can read and list it without a key, so everything written there is public at
  once; never write licensed data or anything derived from it. Checkpoints and working
  files stay in the private `armada-<queue>` bucket.
- Readers need no key. Other workflows read
  `https://s3.carlboettiger.info/public-armada/<queue>/<project>/<file>` directly (DuckDB,
  GDAL `/vsicurl/`, browsers). NRP pulls with an anonymous rclone remote, so no NRP
  credential goes on cirrus and no cirrus key goes on NRP. The endpoint must be quoted
  inside the remote because it contains a colon:
  `rclone copy ":s3,provider=Other,endpoint='https://s3.carlboettiger.info':public-armada/cboettig/<project>" nrp:<bucket>/<project>`.
- Never print a key or put one in a job spec or repo. Presigned URLs in the job file are
  the old workaround; they cannot checkpoint, so use the Secret instead.
- `services/armada/user-storage.sh` in boettiger-lab/k8s creates the bucket, the Secret and
  the user's `public-armada` folder access (called by `add-user.sh`), and rotates or
  removes the key. Carl runs it; it needs the RustFS root key.

## Job state

- `armadactl -c cirrus watch cboettig <jobset> --raw` prints the event history as
  `*api.<Type>Event {json}` lines and then waits forever. Run it under `timeout`, strip the
  prefix and parse: `JobSubmittedEvent` has the annotations, `JobRunningEvent` the node,
  `JobFailedEvent` the reason (`OOMKilled` means the memory limit was hit).
- Cancel with `armadactl -c cirrus cancel job-set cboettig <jobset>` (or `cancel job <id>`).
  The flag form `cancel --queue ... --jobSet ...` prints nothing and cancels nothing.
- `get queue-report cboettig` shows the last scheduling round; `get job-report <id>`
  explains why one job is waiting.
- Check state with one `watch` run when needed, not a polling loop.
