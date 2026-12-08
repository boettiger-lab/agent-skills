# Armada on NRP

This file is about NRP's Armada: the default context, named `main` in the config the lab
Jupyter image ships. A hand-written `~/.armadactl.yaml` may name it differently (`nrp` on
the cirrus host); the right context is the one whose `armadaUrl` is `armada.nrp-nautilus.io`.
The lab's own Armada on cirrus is a separate cluster with its own rules; use the
`cirrus-armada` skill in boettiger-lab/k8s for it, and always pass `-c`.

## Usage policy and preemption

NRP's Armada queue is not a way around the usage policy or preemption. Its default priority
class `armada-default` has value 0, so the usage check applies to every Armada pod after
30 minutes; only k8s `opportunistic` pods are exempt. Preempted Armada jobs are not
rescheduled. Armada's value is microslicing (thousands of short units past the indexed-Job
completion cap) with fair queueing. The full guidance is in SchmidtDSE/geo-workflows: the
`armada-pipeline` and `pod-preemption` skills and the priority section of its `AGENTS.md`.

## The 6-hour kill

NRP's executor sets `activeDeadlineSeconds: 21600` on every pod it creates, and the job
cannot change that. When the pod reaches it, Kubernetes stops the pod with
`DeadlineExceeded` ("Pod was active on the node longer than the specified deadline", exit 137).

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

## Logging in from the Jupyter pod

armadactl's built-in `openIdDeviceAuth` with `cacheRefreshToken` keeps the refresh token in
the OS keyring. The Jupyter pod has no unlocked keyring, so with it every `armadactl` call
asks for a new device login, and a gnome-keyring daemon would not survive pod restarts.

So the `main` context uses `execAuth` with the helper `armada-nrp-token`, which ships in the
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

## Queue and events

Our queue is `biodiversity`, in namespace `biodiversity`. `watch --raw` prints
`*api.<Type>Event {json}` per line, plus `???` for event types armadactl does not name, and
never exits on its own. Run it under `timeout`, capture it to a file, and parse it by prefix.
