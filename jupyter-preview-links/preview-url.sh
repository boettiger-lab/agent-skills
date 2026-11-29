#!/usr/bin/env bash
# Print the full, clickable JupyterHub proxy URL for a server on a local port,
# after checking that the server answers.
#
# Usage: preview-url.sh <port> [path]
#   preview-url.sh 8765 index.html
#   -> https://jupyterhub.cirrus.carlboettiger.info/user/cboettig/proxy/8765/index.html
set -euo pipefail

port="${1:?usage: preview-url.sh <port> [path]}"
path="${2:-}"
path="${path#/}"

# Public origin of the hub. JUPYTERHUB_PUBLIC_URL and VSCODE_PROXY_URI are empty
# on the lab's hubs, so PREVIEW_ORIGIN overrides, and the cirrus hub is the default.
origin="${PREVIEW_ORIGIN:-${JUPYTERHUB_PUBLIC_URL:-}}"
if [ -z "$origin" ] && [ -n "${VSCODE_PROXY_URI:-}" ]; then
    origin=$(printf '%s' "$VSCODE_PROXY_URI" | sed -E 's#^(https?://[^/]+).*#\1#')
fi
if [ -z "$origin" ]; then
    origin="https://jupyterhub.cirrus.carlboettiger.info"
    case "${JUPYTER_IMAGE:-}" in
        *boettiger-lab/k8s*) ;;
        *) echo "WARNING: not the cirrus hub image; set PREVIEW_ORIGIN to this hub's https origin." >&2 ;;
    esac
fi
origin="${origin%/}"

prefix="${JUPYTERHUB_SERVICE_PREFIX:-/user/${JUPYTERHUB_USER:-cboettig}/}"

url="${origin}${prefix}proxy/${port}/${path}"

code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${port}/${path}" || true)
if [ "$code" != "200" ]; then
    echo "WARNING: http://127.0.0.1:${port}/${path} returned ${code:-no answer}; start the server first." >&2
fi
echo "$url"
