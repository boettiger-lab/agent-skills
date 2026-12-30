---
name: nrp-kubernetes
description: >
  The lab's practice on the NRP (National Research Platform / Nautilus) Kubernetes
  cluster, layered on NRP's official `nrp` and `kubernetes` skills. Use whenever running
  kubectl against NRP (namespaces `biodiversity`, `geo-workflows`, `schmidtdse`,
  `boettiger-lab`, `espm-157`), and read it with NRP's `nrp` skill: where the two differ,
  this one records what NRP's admins and developers agreed with the lab. Read it BEFORE
  every `kubectl apply`, `rollout restart` or deploy script that creates pods, in any NRP
  namespace, including a restart of an unchanged manifest. #1 rule: NEVER create a pod
  outside NRP's usage policy; one violation is an incident. Lab Deployments use the burst
  setup (requests at most 1 core and 2 GiB, limits for bursts) and must keep their idle
  footprint inside that request; check manifests with `check-usage.py --manifest` before
  applying. NEVER force-delete pods. A pod stuck in ContainerCreating or pulling an image
  for more than ~5 minutes is a bad node: gracefully delete it. Also covers burst limits
  and bounded caches on lab Deployments, when to use
  opportunistic priority, GPU-node placement for CPU work, calls between namespaces
  (a destination-side NetworkPolicy opens them), the 2-week Deployment exception list,
  check-usage.py, HAProxy ingress for MCP servers, and NRP's Armada (6-hour kill, login
  from the Jupyter pod). Read it before launching a batch job or when a rollout is
  denied with "utilization is too low", and before putting anything in a ConfigMap or
  designing where a job keeps its inputs, results, logs or state: Kubernetes objects are
  not storage. Read it before moving data to or from S3 in a pod: inside the cluster,
  use the internal endpoint. Not for the lab's own cirrus K3s cluster
  (boettiger-lab/k8s): check which cluster kubectl points at first.
metadata:
  author: boettiger-lab
  version: "2.7"
---

# Lab practice on NRP Nautilus

Load NRP's official `nrp` skill for NRP's rules and its `kubernetes` skill for general Job
and debugging help (installation is in this repo's README). This skill adds what is specific
to the lab, and records where NRP's skill wording does not describe the practice NRP's
admins and developers agreed with us.

| Reference | Read it for |
|---|---|
| `references/armada.md` | NRP's Armada queue: the 6-hour kill, logging in from the Jupyter pod, watching events |
| `references/namespaces.md` | Calls between namespaces and the policies that open them; the Berkeley node |

## Never create a violation

Any pod outside NRP's usage ranges is a violation, and one violation is an incident to fix at
once. Never reason about how many violations the account can take: NRP's lock at 4 pods is
its enforcement point, not an allowance (see Differences, item 1).

Every apply, restart or deploy script creates pods, so check what it will create first,
even when the manifest is unchanged and already running. A manifest that has been running
for weeks can already be in violation.

1. **Check the manifest before applying it:**
   ```bash
   python3 <this skill's directory>/check-usage.py --manifest <file, dir or kustomize dir>
   ```
   It fails on any Deployment or StatefulSet that requests more than 1 core or 2 GiB.
2. **Lab Deployments use the burst setup,** like our MCP servers: requests of at most 1 core
   and 2 GiB, which NRP never checks, and limits as high as bursts need. Web apps, tile
   servers and MCP servers sit idle most of the time, so a request sized for load is a
   violation whenever traffic is low.
3. **The idle footprint must fit inside the request.** A pod that idles at 10 GiB on a 2 GiB
   request is not a burst setup; it holds five times its request around the clock. Memory
   that grows with traffic and stays is usually a cache sized as a percentage or left at a
   large default, per worker process. Give each cache a fixed size so the total stays under
   the request (see Bounded caches below).
4. **Do not size requests to a warm footprint instead.** A pod freshly restarted uses a
   fraction of its warm memory, and falls under the 20% floor until traffic fills it.
5. **After deploying,** run `check-usage.py` on that namespace once the pods are 30 minutes
   old, and report any pod outside the ranges as an incident.

### Bounded caches

On 2026-12-22, TiTiler and titiler-stacapi in `espm-157` requested 6 cores and 24 GiB, and
2 cores and 4 GiB. Both idled at 0.01 cores, and titiler-stacapi sat at 10.8 GiB. Each of 4
uvicorn workers had a GDAL block cache of `GDAL_CACHEMAX=5%` (a share of memory, not a size)
and a 256 MiB `CPL_VSIL_CURL_CACHE_SIZE`. With `GDAL_CACHEMAX=128` (MB) and a 64 MiB range
cache per worker, TiTiler peaked at 1.1 GiB under 10,000 tiles per pod and settled below
1 GiB, within a 2 GiB request. For any service with caches:

- Set every cache to a fixed size, and multiply by the number of worker processes.
- Load-test before relying on it: send varied requests straight to the pods (not through a
  front cache) and watch memory level off, reading `anon` in
  `/sys/fs/cgroup/memory.stat` inside the pod.
- If memory keeps creeping after the caches are full, recycle workers by request count
  (for example uvicorn's `--limit-max-requests`).

## Which cluster kubectl points at

The lab also runs its own K3s cluster, cirrus (boettiger-lab/k8s; for its
Armada queue, the `cirrus-armada` skill). The same `kubectl` reaches either one depending on where it runs: in the lab Jupyter
pod it is NRP, but on the cirrus host its `default` context is cirrus with cluster-admin
rights. Before any kubectl command, check:

```bash
kubectl config current-context
kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}'   # NRP: https://67.58.53.148:443
```

Pass `--context` when more than one is configured. Never run a command meant for NRP
without `-n <namespace>`: none of NRP's lab namespaces exist on cirrus, so a namespaced
command fails there instead of landing in cirrus's `default`. Everything in this skill
(usage policy, opportunistic priority, bad-node deletion, HAProxy, NetworkPolicies) is NRP
practice and does not carry over to cirrus.

## Differences from NRP's skill wording

**1. Zero pods in violation.** NRP's policy table lists "Violations allowed: no more than 4
pods". That number is where NRP's enforcement code locks the account. It is not permission.
Our rule is zero pods outside the usage ranges at all times. Never run in the gap below the cap.

**2. Limits on lab Deployments may be well above requests.** NRP's skill says every limit
must be within 20% of its request. That rule is aimed at Jobs, and our Jobs follow it
(Gatekeeper warns on the ratio only for Jobs). Our MCP servers and web apps are
Deployments that sit mostly idle and burst on demand. NRP's admins told the lab to give
them small requests and higher limits rather than reserve resources they rarely use.
Keep that pattern on lab Deployments, with requests within the small-pod exemption and an
idle footprint that fits inside them (see Never create a violation).

**3. Opportunistic priority for large CPU jobs.** NRP's skill mentions
`priorityClassName: opportunistic` only for reaching quota-gated GPUs. NRP's developers
also advised the lab to use it for large preemptible CPU batch work, and we have done so
for over a year. Use it selectively, as described under Priority and sizing. It is not a
default for every pod, and never for Deployments.

## Never force-delete a pod

**Do not** run `kubectl delete pod ... --force --grace-period=0` (or `--force`). It removes
the pod from the API server before the container stops, which can orphan the container,
double-mount an RWO volume or run a StatefulSet twice. If a pod is stuck `Terminating`,
investigate (`describe`, events, node health) or wait, and escalate to NRP admins on Matrix.
The same holds for every resource: never `--grace-period=0`, and never strip finalizers to
clear a PVC or namespace stuck `Terminating`, which abandons the resources they guard.
Force only with Carl's explicit approval, on a diagnosed resource whose graceful path is
confirmed impossible.

## Bad nodes

A pod crashlooping on a node fault (DNS timeout, bad mount), or stuck in `ContainerCreating`
or `Pulling` for more than about 5 minutes, is on a bad node. It does not recover: on
2026-10-26 a pod sat pulling an image on `nrp-00.rcac.purdue.edu` for 4 hours. Delete it
gracefully, and its controller recreates it, usually elsewhere:

```bash
kubectl -n <ns> get pods | grep -E 'ContainerCreating|Pending'          # age > ~5 min?
kubectl -n <ns> describe pod <pod> | grep -E '^Node:|Pulling|Failed|Back-off'
kubectl -n <ns> delete pod <pod>                                        # NO --force
```

If the replacement hangs on the same node, exclude it with a `kubernetes.io/hostname NotIn`
node affinity, as several geo-workflows manifests do. Never let a script wait hours on a pod
that never started: its wait loop should delete any pod still waiting after 5 minutes.

## Everyday operations

- **Always pass `-n <namespace>`.** Our apps live in `biodiversity`, in `schmidtdse` for
  some SchmidtDSE apps and the TiTiler tile servers (SchmidtDSE/titiler-nrp), and in
  `espm-157` for the class JupyterHub. Nothing is in `default`.
- **Deployment name differs from repo name.** Check with `kubectl get deploy -n <ns>`. The
  geo-agent template deploys as `padus`, and biodiversity as `biodiversity-maplibre`.
- **Apply ConfigMaps before restarting.** `rollout restart` uses whatever is already in the
  cluster, and pods re-render `config.json` at start:
  ```bash
  kubectl apply -f k8s/configmap.yaml -n <ns>
  kubectl rollout restart deployment/<name> -n <ns>
  kubectl rollout status  deployment/<name> -n <ns> --timeout=90s
  ```
- **A stuck rollout is usually a bad node.** If `rollout status` hangs more than 2 minutes,
  check `describe pod` and init-container logs, then delete the new pod gracefully. The old
  pod keeps serving throughout (`maxUnavailable: 0`).
- **Change tracked apps through their manifests,** not `kubectl edit`, so git stays
  authoritative. Do not delete PVCs, StatefulSets or namespaces casually.

## Usage policy

NRP's `nrp` skill gives the ranges: GPU above 40% of the request, CPU 20–200%, memory
20–150%. The portal checks running pods every 10 minutes.

**Small pods are exempt.** A pod requesting at most 1 core is never checked on CPU, and one
requesting at most 2 GiB is never checked on memory. Our web apps and MCP servers are
designed around this exemption, so they are never checked even though they sit idle most of
the time. Do not raise them above either threshold.

**Never checked:** opportunistic (negative-priority) pods, JupyterHub pods, and pods younger
than 30 minutes. This is how the portal behaves; NRP's policy page does not list it.

**Zero pods outside the policy, at all times** (see Never create a violation). Treat any
violation as an incident and fix it at once. NRP counts violations across every namespace
we use.
- Past 4 violations, the admission webhook `deployment.nrp-nautilus.io` denies every Deployment
  change on the account, including restarts of small exempt apps, with "Your pods resources
  utilization is too low for account …". The cause is almost always a batch job in another
  namespace, not the app being restarted.
- Violating regularly, even under the cap, can get the account and its namespaces banned.

### Priority and sizing for batch jobs

- **Large preemptible batch work runs at `priorityClassName: opportunistic`:** fan-outs of
  short units, setup jobs and daily CronJob runs, where a preempted pod costs little to redo.
- **Long work** is split into short units where practical, so it can run at opportunistic.
  Multi-hour pods at opportunistic are preempted repeatedly.
- **Pods that must run long** use default priority, with requests sized to measured use and
  limits within 20% of requests. Check them about 30 minutes after launch, and resize or stop
  any pod outside the ranges.
- Long jobs that cannot meet the usage policy at default priority go to Carl's own machines
  through the cirrus Armada queue (`armadactl -c cirrus`; see the `cirrus-armada` skill).

### Checking usage

`check-usage.py` in this skill's directory lists every pod the portal would check and flags
those outside the ranges, using NRP's Prometheus averaged over 30 minutes. It exits 1 when
any checked pod is outside the policy. With `--manifest` it reads manifests instead, before
they are applied:

```bash
python3 <this skill's directory>/check-usage.py                    # every lab namespace
python3 <this skill's directory>/check-usage.py espm-157           # one namespace
python3 <this skill's directory>/check-usage.py --manifest k8s/    # before applying
```

Run `--manifest` before every apply, restart or deploy script. Run the pod check 30 minutes
after any deploy or large default-priority job, before a rollout if anything large is
running, and whenever the webhook denies a Deployment change. Per-user
status is at https://nrp.ai/userinfo/.

## GPU nodes for CPU work

We never request GPUs. Whether a CPU job may land on a GPU node depends on whether it can
be preempted:

- **Opportunistic pods go anywhere.** Add no GPU-node affinity. They use idle CPU, and the
  scheduler preempts them when GPU users need the node, which is what the policy intends.
- **Default-priority pods with large requests prefer non-GPU nodes,** since they cannot be
  preempted and could strand a node's GPUs. Use a *preferred* affinity:
  ```yaml
  affinity:
    nodeAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
        - weight: 100
          preference:
            matchExpressions:
              - key: feature.node.kubernetes.io/pci-10de.present
                operator: NotIn
                values: ["true"]
  ```
- **Never make GPU avoidance a hard requirement by default.** CPU-only nodes are few, and a
  required rule makes our jobs compete for them while idle capacity elsewhere goes unused.

## Batch jobs

Start from NRP's `job-cpu.yaml` template, add `priorityClassName: opportunistic` where it
applies, and set `ephemeral-storage` in requests and limits sized to the scratch disk the job
needs. In `geo-workflows` 50Gi is only the LimitRange default, not a cap; node free disk is
the real ceiling. Indexed Jobs allow at most 200 completions, and NRP asks for no more than
400 Jobs at once.

## Object storage (S3)

The lab's buckets are on NRP's s3-west Ceph storage.

- **Inside the cluster, use the internal endpoint** `http://rook-ceph-rgw-nautiluss3.rook`
  (plain HTTP, path-style). It reaches the same buckets over the cluster network. The public
  host `https://s3-west.nrp-nautilus.io` is for clients outside NRP, browsers and public URLs;
  from a pod it is far slower and throttles parallel requests.
- **Keys:** pods read `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` from the `aws` Secret by
  `secretKeyRef`. Never print a key. Public buckets read anonymously.
- **Large copies:** rclone (provider `Ceph`), not the AWS CLI. Moving data between a PVC and a
  bucket takes a pod that mounts the PVC.

Endpoint details, DuckDB and GDAL settings, and pitfalls are in the `nrp-s3` skill in this
repo.

## Kubernetes objects are not storage

NRP's rule is in its `nrp` skill and in https://nrp.ai/llms.txt. Every object lives in the
etcd database that all namespaces share. ConfigMaps are fine for what they are for: an app's
configuration and small current state, or the inputs and scripts a Job needs so it runs on the
cluster without anyone supervising it from a laptop. What is not fine is leaving them behind.
In December 2026 the lab had 395 stale ConfigMaps in `geo-workflows` and 83 from finished
benchmark runs in `biodiversity`, none ever deleted.

- **A ConfigMap made for a Job must go away with the Job.** Give it an `ownerReference` to
  that Job, so the Job's `ttlSecondsAfterFinished` deletes both. Creating the Job first and
  then the ConfigMap with the Job's uid as owner is enough.
- **An app or CronJob keeps one ConfigMap, updated in place**, not a new one per run or
  version.
- **A ConfigMap added to a Deployment as a stopgap is deleted in the same step that takes
  it out of the Deployment,** for example a ConfigMap mounting a patched file until a new
  image is built. When you create one, label it with the app it belongs to, and record what
  removes it and when somewhere the next session will see (an issue or the session's
  notes). Removing the mount does not delete the ConfigMap; delete it as well.
- **After any rollout or finished Job, list what is left:** `kubectl -n <ns> get cm` and
  delete every ConfigMap you created that nothing uses any more. A ConfigMap no pod mounts
  and no Job owns is stale.
- **Do not use a ConfigMap as a data store** where S3 or a PVC is the natural place: results
  or history that accumulate, logs, datasets. Before storing a result at all, ask whether the
  next run could measure it again from the system, as `check-pending-deletes.py` in glen-ops
  does by listing both buckets.

Do not split a file across several objects to get under the 1 MiB limit. `kubectl apply`
also stores a second full copy of each object in an annotation, which doubles the cost.

## Deployments and the exception list

NRP deletes Deployments after 2 weeks, after three notifications, unless the namespace is on
its exception list for permanent services. `biodiversity` is on the list. Other namespaces
that run long-lived lab services need an exception from the admins through Nautilus Support,
with a short description and an estimated service period.

## Ingress

NRP uses HAProxy. Use `haproxy-ingress.github.io` annotations with `ingressClassName: haproxy`;
nginx annotations are silently ignored, and NRP forbids the `haproxy.org` ones. TLS is
cluster-terminated, so list the hostname with no cert secret. MCP servers need CORS with
`mcp-session-id` in `cors-allow-headers`, and `timeout-tunnel: "3600s"` for streaming. Copy
the Ingress of an existing MCP server, such as `mcp-server-duckdb-ingress` in `biodiversity`.

## Calls between namespaces

NRP drops pod traffic between namespaces, and the client times out. The destination namespace
opens a path with an ingress NetworkPolicy naming the caller's namespace and port; an egress
rule on the caller's side cannot. Two such policies already exist. Read
`references/namespaces.md` before wiring or debugging any call to `<svc>.<other-ns>.svc.cluster.local`.

## Taints and tolerations

Follow NRP's `nrp` skill. Never tolerate `nautilus.io/system` or `nautilus.io/issue`. Tolerate
`nautilus.io/reservation` only with a value the namespace's group is approved for.
`nautilus.io/hardware` and `nautilus.io/science-dmz` may be tolerated when the work needs them.
Never add a toleration with `operator: Exists` and no key. If a pod is `Pending` on a taint,
report the taint to Carl rather than tolerating it.

## Armada on NRP

NRP's Armada (`main` in the image's `~/.armadactl.yaml`, and the default context) kills every pod at 6 hours, and the usage policy applies to
every Armada pod. Read `references/armada.md` before submitting to it or logging in. The lab's
cirrus Armada is a separate cluster; see the `cirrus-armada` skill.
