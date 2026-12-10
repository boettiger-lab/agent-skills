---
name: pod-resources
description: In the lab JupyterHub pod (home is /home/jovyan), read the CPUs and memory actually available to this container, and know which disk is fast. `nproc` prints 1 here because OMP_NUM_THREADS=1; never use it. Use before sizing any multiprocessing pool, parallel sweep, make -j, large in-memory job or several parallel subagents; before blaming slowness on CPU contention; before I/O-heavy work (clones, builds, downloads, many worktrees), since /home/jovyan is slow JuiceFS and /tmp is fast local disk; before writing anything that queues or waits on cluster work; and before running DuckDB, GDAL, geopandas or any other spatial query over the lab's S3 datasets (H3 hex parquet, STAC catalog data) in this pod: those go to the duckdb-geo MCP server.
---

# Sizing parallel work to the container

This describes the lab Jupyter pod: home at `/home/jovyan` on JuiceFS, `OMP_NUM_THREADS=1`.
On a workstation or the cirrus host itself, home is local disk and the JuiceFS notes do not
apply; the resource script still works.

The pod's CPU and memory allocations change over time. Never size a job from a remembered number. Query them at the moment you launch.

## Check

```sh
python3 ~/.claude/skills/pod-resources/resources.py [MB_PER_WORKER] [HEADROOM_MB]
```

This prints the usable CPUs, the cgroup memory limit, the memory in use (excluding reclaimable page cache) and the memory available, plus a suggested worker count.

## In Python

```python
import os, sys
sys.path.insert(0, os.path.expanduser("~/.claude/skills/pod-resources"))
from resources import safe_workers, cpus, memory_mb
workers = safe_workers(mb_per_worker=250, headroom_mb=3000)
```

## Pitfalls

- `nproc` honours `OMP_NUM_THREADS` and can report 1 on a many-core pod. Use the script (CPU affinity, capped by `/sys/fs/cgroup/cpu.max`).
- Keep `OMP_NUM_THREADS=1` inside workers, so each process uses one thread.
- Estimate per-worker memory from one run (peak RSS), then add headroom: other processes share the limit.
- Exceeding `memory.max` gets the pod OOM-killed, and the limit is shared by every Claude session and kernel in the pod. Re-check before each large launch or before starting several subagents at once. `/sys/fs/cgroup/memory.peak` and the `oom_kill` count in `memory.events` show whether the pod has come close.
- Never `pkill -f` a pattern that also matches your own shell command line; kill by PID.

## Spatial queries go to the duckdb-geo MCP server

Run queries over the lab's S3 data (H3 hex parquet, GeoParquet, the STAC catalog's datasets) on the duckdb-geo MCP server with `mcp__duckdb-geo__query`. Don't run them in a local DuckDB, GDAL or geopandas process in this pod. This is the same geo-query server GLEN apps use (`duckdb-mcp` on NRP), sized for these joins and close to the data.

- A statewide or national H3 join can take gigabytes, and the pod's memory limit is shared by every session and kernel in it. On 2026-12-10 Carl stopped a local DuckDB test harness that ran a GLEN app's report queries over California, statewide, in the pod.
- Testing an app's SQL on the server also gives the timings its readers will see.
- Python or a shell script may still prepare SQL locally, for example filling an app's `{{TOKENS}}`, and send the result to the MCP tool. Only the query runs on the server.
- Local DuckDB is fine for small files that are already local, or for a query over one known `h0` partition. When in doubt, use the server.

## Disk: home is JuiceFS, everything else is local

`/home/jovyan` is a JuiceFS FUSE mount (`df -hT ~` shows `fuse.juicefs`). It is network-backed, slow under load, and has failed with `input/output error` on small files such as `~/.kube/config` and the kubectl OIDC token lock while other sessions were busy. Everything outside home, including `/tmp` and the session scratchpad, is the pod's local overlay disk and much faster.

- Put scratch files, build output, downloads and temporary clones or git worktrees under `/tmp` or the scratchpad, not home.
- Keep in home only what must survive a pod restart: the repos themselves, configs, memory.
- An `input/output error` from a file under home is the filesystem, not the program; retry it, and move I/O-heavy work to local disk.

### Don't run work queues from this pod

Batch work belongs in a queue the cluster manages: Kubernetes Jobs, Armada, Kueue. Each task should run to completion there and write its result to S3 or a PVC. Don't run a supervisor or a polling loop from this pod. A local supervisor breaks on things unrelated to the work, and a kubectl loop loads JuiceFS. On 2026-11-25 a local no-harness supervisor lost tasks to an admission-webhook outage, a JuiceFS I/O error and an expired kubectl login. Its `kubectl get` loops, each reading the several hundred small files of `~/.kube/cache` from JuiceFS, exhausted the mount's ports to its metadata database, and writes to home failed.

- To wait for one thing, use a single blocking call (`kubectl wait --for=condition=complete job/NAME --timeout=...`) or a watch, not a loop.
- Only where a loop is truly unavoidable, check no more often than every 30 seconds once things are running.
- Don't move kubectl's cache with `KUBECACHEDIR`. `~/.kube/cache` also holds the NRP login (`oidc-login`), so a moved cache has no token and every call fails with a device-code `invalid_grant` error. Tried on 2026-11-25, it failed every no-harness task started afterwards.
