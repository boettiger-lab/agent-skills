---
name: jupyter-preview-links
description: How to give Carl links and text in his terminal, which is tmux inside JupyterHub and cannot copy to the system clipboard. Use whenever you give Carl any URL to open (a deployed app, a PR, an artifact), start a local web server or serve an HTML file for him to preview, or draft text he must paste somewhere else (a message for another agent, a Slack or GitHub comment, a browser form).
metadata:
  author: boettiger-lab
  version: "2.0"
---

# Links and text for Carl's terminal

Carl works in Claude Code inside tmux in a JupyterHub terminal. That terminal cannot reach
the system clipboard, so he cannot copy text out of the chat. He can click only a literal
URL written out in full.

## Links

Write every link as the complete https URL in plain text, on its own line, with a short
label before it if useful:

Grants mockup preview: https://jupyterhub.cirrus.carlboettiger.info/user/cboettig/proxy/8765/index.html

- Never use markdown link syntax `[text](url)`: only the text shows, and it is not clickable.
- Never put the URL in a code span, angle brackets, bold or other markup, and end the line
  after it with no trailing punctuation.
- Never give a partial path, a bare port, `localhost` or `127.0.0.1`.
- Put it in the final message, not only in a tool call.

## Local previews

1. Start the server in the background (the Bash tool's `run_in_background`), bound to
   127.0.0.1 on a free port in 8000–9999 (`ss -ltn | grep :8765` to check):
   ```bash
   cd <dir> && python3 -m http.server 8765 --bind 127.0.0.1
   ```
2. Build and check the link:
   ```bash
   bash <this skill's directory>/preview-url.sh 8765 index.html
   ```
   It prints `<hub origin><JUPYTERHUB_SERVICE_PREFIX>proxy/8765/index.html` and warns if the
   server does not answer. The origin defaults to the cirrus hub; on another hub, set
   `PREVIEW_ORIGIN` to its https origin.
3. Write the printed URL in the reply.

`proxy/P/` strips the prefix before forwarding, so pages with relative paths work unchanged;
a page requesting absolute paths (`/data.js`) needs `proxy/absolute/P/`. The preview uses
Carl's hub login, so it is private to him. A link for other people needs a real deployment
or a published artifact.

## Text to paste

- **To another tmux session** (another agent or shell): print the text as plain lines with
  no markdown wrapping. He copies it with tmux's own buffer.
- **Anywhere outside tmux** (browser, Slack, GitHub, email): also write it to a file under
  `~/tmp/` with a descriptive name, such as `~/tmp/note-for-k3s-agent.md`, and give the full
  path. He opens it in Jupyter and copies from there.

When unsure where it is going, do both.
