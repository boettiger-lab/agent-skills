---
name: nrp-kubernetes
description: >
  The lab's practice on the NRP (National Research Platform / Nautilus) Kubernetes
  cluster, layered on NRP's official `nrp` and `kubernetes` skills. Use whenever running
  kubectl against NRP (namespaces `biodiversity`, `geo-workflows`, `schmidtdse`,
  `boettiger-lab`), and read it with NRP's `nrp` skill: where the two differ, this one
  records what NRP's admins and developers agreed with the lab. #1 safety rule: NEVER
  force-delete pods. A pod stuck in ContainerCreating or pulling an image for more than
  ~5 minutes is a bad node: gracefully delete it. Also covers zero pods in violation
  (the 4-pod cap is not an allowance), burst limits on lab Deployments, when to use
  opportunistic priority, GPU-node placement for CPU work, calls between namespaces
  (a destination-side NetworkPolicy opens them), the 2-week Deployment exception list,
  check-usage.py, HAProxy ingress for MCP servers, and NRP's Armada (6-hour kill, login
  from the Jupyter pod). Read it before launching a batch job or when a rollout is
  denied with "utilization is too low".
metadata:
  author: boettiger-lab
  version: "2.0"
---

# Lab practice on NRP Nautilus

NRP publishes official agent skills in `nrp-nautilus/sdsc-marketplace`. Load its `nrp`
skill for NRP's rules (access, policies, GPUs, storage classes, the managed LLM endpoint,
templates) and its `kubernetes` skill for general Job and debugging help. This skill adds
what is specific to the lab, and records three places where NRP's skill wording does not
describe the practice NRP's admins and developers agreed with us.

## Installing the official skills

The official skills are plain skill folders, so one install serves Claude Code and
OpenCode alike. Clone the repository and link the folders into `~/.claude/skills`:

```bash
git clone https://github.com/nrp-nautilus/sdsc-marketplace.git ~/.local/share/sdsc-marketplace
for s in ~/.local/share/sdsc-marketplace/plugins/nrp-nautilus/skills/*/; do
  ln -s "$s" ~/.claude/skills/"$(basename "$s")"
done
git -C ~/.local/share/sdsc-marketplace pull      # to update
```

NRP's docs page also describes a preflight script and a Claude Code guard hook. As of
2026-11-28 neither is in the repository. If NRP adds the hook, check it against the burst
limits on our Deployments below before enabling it.

## Differences from NRP's skill wording

**1. Zero pods in violation.** NRP's policy table lists "Violations allowed: no more than 4
pods". That number is where NRP's enforcement code locks the account. It is not permission.
The policy is that pods use what they request, and our rule is zero pods outside the
usage ranges at all times. Never run in the gap below the cap. See Usage policy below.

**2. Limits on lab Deployments may be well above requests.** NRP's skill says every limit
must be within 20% of its request. That rule is aimed at Jobs, and our Jobs follow it
(Gatekeeper warns on the ratio only for Jobs). Our MCP servers and web apps are
Deployments that sit mostly idle and burst on demand. NRP's admins told the lab to give
them small requests and higher limits rather than reserve resources they rarely use.
Keep that pattern on lab Deployments, and keep their requests within the small-pod
exemption.

**3. Opportunistic priority for large CPU jobs.** NRP's skill mentions
`priorityClassName: opportunistic` only for reaching quota-gated GPUs. NRP's developers
also advised the lab to use it for large preemptible CPU batch work, and we have done so
for over a year. Use it selectively, as described under Priority and sizing. It is not a
default for every pod, and never for Deployments.

## Never force-delete a pod

**Do not** run `kubectl delete pod ... --force --grace-period=0` (or `--force`).

Force-delete removes the pod from the API server before the kubelet confirms the
container stopped. On a shared cluster it can orphan the container on the node, leave an
RWO volume double-mounted or a StatefulSet running twice, and hide the real problem.
If a pod is stuck `Terminating`, investigate (`describe`, events, node health) or wait;
escalate to NRP admins on Matrix. The `k8s-never-force-delete` skill has the general rule.

## Bad nodes

A crashlooping or stuck pod caused by a node problem (DNS timeout, bad mount) is fixed by
a plain graceful delete. The controller recreates it, often on a healthy node:

```bash
kubectl delete pod <pod> -n <ns>      # NO --force, NO --grace-period=0
```

A pod stuck in `ContainerCreating` or `Pulling` for more than about 5 minutes is a network
or DNS fault on that node, not a slow download, and it does not recover. On 2026-10-26 an
orchestrator pod sat in `Pulling image "bitnami/kubectl:latest"` on `nrp-00.rcac.purdue.edu`
for 4 hours until the runner's timeout killed it. One graceful delete would have cost a minute.

```bash
kubectl -n <ns> get pods | grep -E 'ContainerCreating|Pending'          # age > ~5 min?
kubectl -n <ns> describe pod <pod> | grep -E '^Node:|Pulling|Failed|Back-off'
kubectl -n <ns> delete pod <pod>                                        # graceful; the Job recreates it
```

If the replacement lands on the same node and hangs again, keep the workload off that node
with a `kubernetes.io/hostname NotIn [...]` node affinity (several manifests in
data-workflows already exclude known broken-egress hosts this way).

Never let a script wait hours on a pod that never started. Watch for the stuck state in
the wait loop and act on it:

```bash
# any pod of the job still waiting after 5 min -> bad node, reschedule it
kubectl -n <ns> get pods -l job-name=<job> -o json | python3 -c '
import json, sys, datetime as d
now = d.datetime.now(d.timezone.utc)
for p in json.load(sys.stdin)["items"]:
    cs = (p["status"].get("containerStatuses") or [{}])[0].get("state", {})
    age = (now - d.datetime.fromisoformat(p["metadata"]["creationTimestamp"].replace("Z", "+00:00"))).total_seconds()
    if "waiting" in cs and age > 300: print(p["metadata"]["name"])' | xargs -r kubectl -n <ns> delete pod
```

## Everyday operations

- **Always pass `-n <namespace>`.** Our apps live in `biodiversity`, and in `schmidtdse`
  for some SchmidtDSE apps. Nothing is in `default`.
- **Deployment name differs from repo name.** Check first with `kubectl get deploy -n <ns>`.
  The geo-agent template deploys as `padus`, and biodiversity as `biodiversity-maplibre`.
- **Apply ConfigMaps before restarting.** `rollout restart` recycles pods with whatever is
  already in the cluster, and pods re-render `config.json` (envsubst) at start:
  ```bash
  kubectl apply -f k8s/configmap.yaml -n <ns>
  kubectl rollout restart deployment/<name> -n <ns>
  kubectl rollout status  deployment/<name> -n <ns> --timeout=90s
  ```
- **Diagnose a bad rollout** with `get pods`, `describe pod` (State, Reason, Events) and
  `logs <pod> -c <initContainer>`, where git-clone failures show. If `rollout status` hangs
  more than 2 minutes, the new pod has probably landed on a broken node: delete it
  gracefully. The old pod keeps serving throughout (`maxUnavailable: 0`), so a
  crashlooping new pod during a rollout is usually not yet an outage.
- **Change tracked apps through their manifests.** Do not `kubectl edit` live objects;
  change the repo and `kubectl apply`, so git stays authoritative.
- **Do not delete PVCs, StatefulSets or namespaces casually.** That loses data.

## Usage policy

Pods must use what they request. The NRP portal checks running pods every 10 minutes, and a
pod is outside the policy when its use falls outside these ranges of its request:

| Resource | Allowed use | Checked only when the pod requests |
|---|---|---|
| GPU | above 40% | any GPU |
| CPU | 20%–200% | more than 1 core |
| Memory | 20%–150% | more than 2 GiB |

**Small pods are exempt.** A pod requesting at most 1 core is never checked on CPU, and one
requesting at most 2 GiB is never checked on memory. Our web apps and MCP servers are
designed around this exemption: they request 1 core or less and 2Gi or less, so they are
never checked even though they sit idle most of the time. Do not raise them above either
threshold. An idle server just over 2Gi would be checked and out of range.

**Never checked:** opportunistic (negative-priority) pods, JupyterHub pods, and pods younger
than 30 minutes. This is how the portal behaves; NRP's policy page does not list it.

**Zero pods outside the policy, at all times.** Every pod we run must stay inside these
ranges or be exempt. A pod in violation is never acceptable, not even one, not even briefly.

NRP's code allows each user **4 violating pods**, counted across every namespace they use,
before it acts. That cap is enforcement, not an allowance or a budget: it exists so an
honest mistake does not immediately lock the account. Treat any violation as an incident
and fix it at once.
- Past the cap, the admission webhook `deployment.nrp-nautilus.io` denies every Deployment
  change on the account, including restarts of small exempt apps, with "Your pods resources
  utilization is too low for account …". When a restart is denied this way, the cause is
  almost always a batch job in another namespace, not the app being restarted.
- Violating regularly, even under the cap, can get the account and its namespaces banned.

### Priority and sizing for batch jobs

- **Large preemptible batch work runs at `priorityClassName: opportunistic`.** This covers
  fan-outs of short units, setup jobs and daily CronJob runs, where a preempted pod costs
  little to redo. Opportunistic pods use idle capacity and yield to everyone else.
- **Long work** is split into short units where that is practical, so it can run at
  opportunistic. Multi-hour pods at opportunistic are preempted repeatedly.
- **Pods that must run long** use default priority, with requests sized to measured use
  (memory 20–150% of the request, CPU 20–200%) and limits within 20% of requests. Check
  them about 30 minutes after launch, before the portal does. A pod outside the ranges is a
  violation to fix immediately, by resizing or stopping it.
- Long jobs that cannot meet the usage policy at default priority belong on Carl's own
  machines through the cirrus Armada queue (`armadactl -c cirrus`; see `cirrus-armada`).

### Checking usage

`check-usage.py` in this skill's directory lists every pod the portal would check and flags
those outside the ranges:

```bash
python3 <this skill's directory>/check-usage.py                    # biodiversity geo-workflows schmidtdse
python3 <this skill's directory>/check-usage.py geo-workflows      # one namespace
```

It reads pod specs with `kubectl` and use from NRP's Prometheus
(`https://prometheus.nrp-nautilus.io`, no authentication needed), averaged over 30 minutes,
and exits 1 when any checked pod is outside the policy. Treat a result near a boundary as a
warning. Run it about 30 minutes after launching a default-priority job above 1 core or
2 GiB, before a rollout if anything large is running, and whenever the webhook denies a
Deployment change. Per-user status is at https://nrp.ai/userinfo/.

## GPU nodes for CPU work

We never request GPUs. Whether a CPU job may land on a GPU node depends on whether it can
be preempted:

- **Opportunistic pods go anywhere.** Add no GPU-node affinity. They use idle CPU, and the
  scheduler preempts them when GPU users need the node, which is what the policy intends.
- **Default-priority pods with large requests prefer non-GPU nodes.** They cannot be
  preempted, so they can hold a GPU node's CPU and memory and strand its GPUs. Use a
  *preferred* node affinity, not a required one, so the job still runs when CPU-only nodes
  are busy:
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

## Batch job example

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: my-job
spec:
  backoffLimit: 2
  ttlSecondsAfterFinished: 10800
  template:
    spec:
      priorityClassName: opportunistic
      restartPolicy: Never
      containers:
        - name: worker
          image: ghcr.io/boettiger-lab/datasets:latest
          command: ["bash", "-c", "echo hello"]
          resources:
            requests: {cpu: "4", memory: "8Gi", ephemeral-storage: "20Gi"}
            limits:   {cpu: "4", memory: "8Gi", ephemeral-storage: "20Gi"}
```

Size `ephemeral-storage` to the scratch disk the job needs. In `geo-workflows` 50Gi is only
the LimitRange default, not a cap; larger requests are admitted, and node free disk is the
real ceiling. Indexed Jobs allow at most 200 completions, and NRP asks for no more than 400
Jobs at once because it has no fair queue.

## Deployments and the exception list

NRP deletes Deployments after 2 weeks unless the namespace is on its exception list for
permanent services, after three notifications. `biodiversity` is on the list. Other
namespaces that run long-lived lab services need an exception from the admins through
Nautilus Support, with a short description and an estimated service period.

## Secrets

**S3 credentials** (`aws` secret):
```yaml
env:
  - name: AWS_ACCESS_KEY_ID
    valueFrom: {secretKeyRef: {name: aws, key: AWS_ACCESS_KEY_ID}}
  - name: AWS_SECRET_ACCESS_KEY
    valueFrom: {secretKeyRef: {name: aws, key: AWS_SECRET_ACCESS_KEY}}
```

**Rclone config** (`rclone-config` secret):
```yaml
volumeMounts:
  - name: rclone-config
    mountPath: /root/.config/rclone
    readOnly: true
volumes:
  - name: rclone-config
    secret:
      secretName: rclone-config
```

## Ingress

NRP uses HAProxy, not nginx. Use `haproxy-ingress.github.io` annotations; nginx annotations
are silently ignored, and NRP forbids the `haproxy.org` ones. TLS is cluster-terminated, so
list the hostname with no cert secret.

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: my-ingress
  annotations:
    haproxy-ingress.github.io/cors-enable: "true"
    haproxy-ingress.github.io/cors-allow-origin: "*"
    haproxy-ingress.github.io/cors-allow-methods: "GET, POST, OPTIONS"
    haproxy-ingress.github.io/cors-allow-headers: "DNT,X-CustomHeader,Keep-Alive,User-Agent,X-Requested-With,If-Modified-Since,Cache-Control,Content-Type,Authorization,mcp-session-id"
    haproxy-ingress.github.io/cors-allow-credentials: "true"
    haproxy-ingress.github.io/cors-max-age: "86400"
    haproxy-ingress.github.io/timeout-server: "600s"
    haproxy-ingress.github.io/timeout-tunnel: "3600s"  # required for SSE/WebSocket
spec:
  ingressClassName: haproxy
  tls:
    - hosts:
        - my-service.nrp-nautilus.io
  rules:
    - host: my-service.nrp-nautilus.io
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: my-service
                port:
                  number: 80
```

MCP servers need `mcp-session-id` in `cors-allow-headers`.

## Calls between namespaces

NRP drops pod traffic between namespaces by default. A call to
`<svc>.<other-ns>.svc.cluster.local` hangs until the client's own timeout: DuckDB reports
`Timeout was reached` after 120 s, and nginx reports `upstream timed out`. Traffic within one
namespace, to cluster DNS and to NRP's platform services still works.

**The destination namespace opens a call with an ingress NetworkPolicy.** It names the
caller's namespace and the target port. An egress rule on the caller's side cannot open it.
Two such policies already exist, both created by NRP admins on 2026-11-11 and labelled
`nrp.ai/policy: cross-ns-allow`:

| Policy | Opens | To |
|---|---|---|
| `boettiger-lab/cross-ns-rustfs-from-schmidtdse` | rustfs S3, port 9000 | `schmidtdse` |
| `biodiversity/cross-ns-open-llm-proxy-from-boettiger-lab` | open-llm-proxy, port 8002 | `boettiger-lab` |

Tested 2026-11-28 from a throwaway pod in `schmidtdse`: rustfs S3 on port 9000 answered in
0.4 s, rustfs-console on the unlisted port 9001 timed out, and rustfs's public ingress still
answered.

To open a new path, copy one of these policies: change the pod selector, the caller
namespace and the port, and keep its first three rules. Once any NetworkPolicy selects a
pod, only the traffic it allows gets through, and those rules keep the pod's own namespace,
the HAProxy ingress and NRP's platform services working. Every pod in the caller namespace
is admitted, so the service must authenticate its clients.

- **Our own egress policies still apply.** The `*-mcp-containment` policies in `schmidtdse`
  let the MCP servers reach only public IPs on ports 80 and 443, so those servers use public
  hosts such as `s3-west.nrp-nautilus.io` and `https://rustfs.nrp-nautilus.io`. Widening one
  is a lab design choice.
- **Without a policy, call the public https ingress** of the other service, for example
  `https://rustfs.nrp-nautilus.io` with `use_ssl=true` for an S3 client.
- **Check before wiring a cross-namespace call:** grep app configs for `.svc.cluster.local`
  hosts outside the app's own namespace, and confirm a policy covers each one.

## Dedicated node

`stratus1.nrp-espm.berkeley.edu` is Berkeley-owned, but as of 2026-11-04 it is an ordinary
shared node: its only taint is the soft GPU taint (`nvidia.com/gpu=Exists:PreferNoSchedule`),
it carries pods from many other namespaces, and it has 2 GPUs (124 CPUs, ~1.5 TiB). It offers
no protection from preemption. Node objects are not readable with our account, but NRP's
Prometheus is:

```bash
curl -s -G https://prometheus.nrp-nautilus.io/api/v1/query \
  --data-urlencode 'query=kube_node_spec_taint{node="stratus1.nrp-espm.berkeley.edu"}'
```

## Taints and tolerations

Follow NRP's `nrp` skill. By default pods run only on nodes with no taints. Never tolerate
`nautilus.io/system` or `nautilus.io/issue`. Tolerate `nautilus.io/reservation` only with a
value the namespace's group is approved for. `nautilus.io/hardware` and
`nautilus.io/science-dmz` may be tolerated when the work needs them. Never add a toleration
with `operator: Exists` and no key. If a pod is `Pending` on a taint, report the taint from
`kubectl describe pod` to Carl rather than tolerating it.

## Armada on NRP

This section is about NRP's Armada (`armadactl -c main`, the default context). The lab's own
Armada on cirrus is a separate cluster with its own rules; use the `cirrus-armada` skill for
it, and always pass `-c`.

NRP's Armada queue is not a way around the usage policy or preemption. Its default priority
class `armada-default` has value 0, so the usage check applies to every Armada pod after
30 minutes; only k8s `opportunistic` pods are exempt. Preempted Armada jobs are not
rescheduled. Armada's value is microslicing (thousands of short units past the indexed-Job
completion cap) with fair queueing. The full guidance is in boettiger-lab/data-workflows: the
`armada-pipeline` and `pod-preemption` skills and the priority section of its `AGENTS.md`.

**NRP's Armada kills every pod at 6 hours, and the job cannot change that.** NRP's executor
sets `activeDeadlineSeconds: 21600` on every pod it creates. When the pod reaches it,
Kubernetes stops the pod with `DeadlineExceeded` ("Pod was active on the node longer than the
specified deadline", exit 137).
- On 2026-11-17 two test jobs settled this. One set `activeDeadlineSeconds: 86400` and one
  set none. The job records showed 86400 and the server default of 259200 (72 h), but both
  pods ran with 21600. That same day the limit killed two benchmark workers mid-segment at
  exactly 6h00m.
- NRP's policy destroys any pod without a controller after 6 hours, as interactive. Armada
  creates bare pods, so this is very likely the same rule applied to them. NRP's docs do not
  mention Armada.

What follows from it:
- Keep each Armada job well under 6 h of running time.
- A worker that loops over many units is killed mid-unit at 6 h. Make units resumable, and
  write progress to S3 as it goes.
- Run anything that must live longer than 6 h as an ordinary k8s Job, sized to meet the
  usage policy.
- Small jobs can wait in Armada's queue for half an hour before they get a pod (about
  29 min on 2026-11-17).

### Logging in to NRP's Armada from the Jupyter pod

armadactl's built-in `openIdDeviceAuth` with `cacheRefreshToken` keeps the refresh token in
the OS keyring. The Jupyter pod has no unlocked keyring, so with it every `armadactl` call
asks for a new device login, and a gnome-keyring daemon would not survive pod restarts.

So the `main` context uses `execAuth` with the helper `armada-nrp-token`, which ships in this
skill's folder. It keeps the tokens in `~/.config/armada/nrp-token.json` (mode 0600), reads
NRP's Authentik endpoints from the issuer's discovery document, and renews the token from the
refresh token when it nears expiry. Set it up once per home directory:

```sh
ln -s ~/.claude/skills/nrp-kubernetes/armada-nrp-token ~/.local/bin/armada-nrp-token
```

```yaml
# ~/.armadactl.yaml
contexts:
  main:
    armadaUrl: armada.nrp-nautilus.io:50051
    execAuth:
      cmd: armada-nrp-token
```

Tested 2026-11-26: the server accepts the ID token, tokens last 30 minutes, renewal works
without a prompt (Authentik rotates the refresh token each time), and a trivial job ran and
succeeded on node-2-9.sdsc.optiputer.net.

How long an unused refresh token lasts is not yet measured. The first login needs a human:
run `armada-nrp-token` on its own in a shell that shows stderr (the link does not display
inside Claude Code) and approve the Authentik link. armadactl gives each call only 10 s, too
short to log in from inside a command.

Our queue is `biodiversity`, in namespace `biodiversity`. `watch --raw` prints
`*api.<Type>Event {json}` per line, plus `???` for event types armadactl does not name, and
never exits on its own. Run it under `timeout`, capture it to a file, and parse it by prefix.

## Common pitfalls

1. **A pod in violation.** A default-priority pod above 1 core or 2 GiB that uses less than
   20% of its request is a violation. Zero is the rule; see Usage policy.
2. **Missing resource requests or limits.** Gatekeeper denies the Job or Deployment.
3. **`sleep` in a batch Job.** NRP bans accounts for it.
4. **`rollout restart` without `kubectl apply`.** Config changes do not take effect.
5. **nginx or `haproxy.org` ingress annotations.** Use `haproxy-ingress.github.io`.
6. **A required GPU-node avoidance rule.** It strands our jobs on the few CPU-only nodes.
7. **Calling a Service in another namespace without a destination-side policy.** The client
   times out; see Calls between namespaces.
