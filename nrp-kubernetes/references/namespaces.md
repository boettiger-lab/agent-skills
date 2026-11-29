# Calls between namespaces

NRP drops pod traffic between namespaces by default. A call to
`<svc>.<other-ns>.svc.cluster.local` hangs until the client's own timeout: DuckDB reports
`Timeout was reached` after 120 s, and nginx reports `upstream timed out`. Traffic within one
namespace, to cluster DNS and to NRP's platform services still works.

## Destination-side policies

The destination namespace opens a call with an ingress NetworkPolicy that names the caller's
namespace and the target port. An egress rule on the caller's side cannot open it. Two such
policies exist, both created by NRP admins on 2026-11-11 and labelled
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

## Our own egress policies

The `*-mcp-containment` policies in `schmidtdse` let the MCP servers reach only public IPs on
ports 80 and 443, so those servers use public hosts such as `s3-west.nrp-nautilus.io` and
`https://rustfs.nrp-nautilus.io`. Widening one is a lab design choice. Without a
destination-side policy, call the other service's public https ingress, for example
`https://rustfs.nrp-nautilus.io` with `use_ssl=true` for an S3 client.

Before wiring a cross-namespace call, grep app configs for `.svc.cluster.local` hosts outside
the app's own namespace, and confirm a policy covers each one.

# Dedicated node

`stratus1.nrp-espm.berkeley.edu` is Berkeley-owned, but as of 2026-11-04 it is an ordinary
shared node: its only taint is the soft GPU taint (`nvidia.com/gpu=Exists:PreferNoSchedule`),
it carries pods from many other namespaces, and it has 2 GPUs (124 CPUs, ~1.5 TiB). It offers
no protection from preemption. Node objects are not readable with our account, but NRP's
Prometheus is:

```bash
curl -s -G https://prometheus.nrp-nautilus.io/api/v1/query \
  --data-urlencode 'query=kube_node_spec_taint{node="stratus1.nrp-espm.berkeley.edu"}'
```
