---
name: python-env
description: >-
  Which Python interpreter and environment to use. Consult BEFORE `pip install`, before
  running a Python script or module, and before choosing an interpreter. Triggers on:
  pip install, python3 script.py, python -m, venv, virtualenv, uv, conda, "which python",
  ModuleNotFoundError, externally-managed-environment.
license: Apache-2.0
metadata:
  author: boettiger-lab
  version: "2.0"
---

# Python environment

Never install into the operating system's Python (`/usr/bin/python3`), and never use
`sudo pip`. Choose an environment in this order:

1. **The project's own venv.** If the repo has `.venv/` or `venv/`, use it
   (`source .venv/bin/activate`, or `uv run`).
2. **The image's venv in the Jupyter pod.** Here `python3` is `/opt/venv/bin/python3`, a
   writable venv owned by the user, so `pip install` into it is fine for exploratory work.
   A package a project depends on belongs in that project's requirements instead.
3. **A new project venv** when the project needs its own dependencies:
   ```bash
   uv venv .venv && source .venv/bin/activate && uv pip install -r requirements.txt
   ```

On a machine without `/opt/venv` (a laptop), skip step 2. Docker images such as
`ghcr.io/boettiger-lab/datasets:latest` are an option there; Docker is not available in the
Jupyter pod.
