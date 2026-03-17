# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A Docker Compose deployment that turns a Claude Code Max subscription into a self-hosted API gateway. It wraps the pre-built `eceasy/cli-proxy-api` Docker image (`router-for-me/CLIProxyAPI` on GitHub). No Nginx — auth is handled by `api-keys` in `config.yaml`.

There is no application code to compile or test — this is purely infrastructure configuration.

## Deployed Instance

- **VPS**: `209.195.17.34` (SSH alias: `svs`)
- **Endpoint**: `http://209.195.17.34:8317`
- **Deploy path**: `/opt/claude-proxy/`
- **Ports 80/443** are occupied by Trojan on this VPS — Nginx is intentionally excluded

## Common Operations

```bash
# Deploy / update config
scp config.yaml svs:/opt/claude-proxy/config.yaml
scp docker-compose.yml svs:/opt/claude-proxy/docker-compose.yml
ssh svs "cd /opt/claude-proxy && sudo docker compose restart cliproxy"

# Service management
ssh svs "cd /opt/claude-proxy && sudo docker compose up -d"
ssh svs "cd /opt/claude-proxy && sudo docker compose ps"
ssh svs "cd /opt/claude-proxy && sudo docker compose logs -f"

# Refresh OAuth token (when Claude session expires — see OAuth Login below)
ssh svs "cd /opt/claude-proxy && ./reauth.sh"
```

## Architecture

```
Client → CLIProxyAPI (:8317) → Claude API
```

- **CLIProxyAPI** (`config.yaml`) — Pre-built Go binary (`eceasy/cli-proxy-api`). Auth via `api-keys`, translates OpenAI ↔ Anthropic formats, Claude OAuth tokens in `auths/`, logs in `logs/`
- No Nginx layer — `api-keys` in `config.yaml` replaces nginx-based Bearer auth

## OAuth Login (First Time / Token Expired)

Claude OAuth requires a browser callback to `localhost:54545`. On a headless VPS, use an SSH tunnel:

**Step 1 — Start the login container on VPS:**
```bash
ssh svs "cd /opt/claude-proxy && sudo docker run --rm \
  -p 54545:54545 \
  -v \"\$(pwd)/config.yaml:/CLIProxyAPI/config.yaml\" \
  -v \"\$(pwd)/auths:/root/.cli-proxy-api\" \
  eceasy/cli-proxy-api:latest \
  /CLIProxyAPI/CLIProxyAPI --claude-login > /tmp/oauth-out.txt 2>&1 &
sleep 8 && cat /tmp/oauth-out.txt"
```

**Step 2 — In a new local terminal, open the SSH tunnel:**
```bash
ssh -L 54545:127.0.0.1:54545 svs
```

**Step 3 — Visit the printed URL in browser.** Token saves to `auths/` automatically.

**Step 4 — Restart cliproxy:**
```bash
ssh svs "cd /opt/claude-proxy && sudo docker compose restart cliproxy"
```

Token file is saved as `auths/<claude-email>.json`.

## Client Configuration

```bash
# Claude Code
export ANTHROPIC_BASE_URL=http://209.195.17.34:8317
export ANTHROPIC_API_KEY=<api-key>
export CLAUDE_CODE_ATTRIBUTION_HEADER=0   # prevents attribution header (recommended)
claude
```

```yaml
# OpenClaw (~/.openclaw/config.yaml)
gateway:
  provider: openai
  base_url: http://209.195.17.34:8317/v1
  api_key: <api-key>
  model: claude-sonnet-4-6
```

## Known Limitations

- **Tool Search disabled** — Claude Code checks that `ANTHROPIC_BASE_URL == api.anthropic.com` client-side; third-party proxies can't bypass this
- **No HTTPS** — ports 80/443 are taken by Trojan; acceptable for trusted-network use. To add HTTPS later: reconfigure Trojan ports + add Nginx, or enable CLIProxyAPI's built-in TLS (`tls.enable: true` in config.yaml with a self-signed cert). Cloudflare Tunnel is NOT suitable — it doesn't support SSE (streaming would break)
- **Ban risk** — single-user self-hosted usage has low documented risk. Main risk factor is the datacenter IP (`209.195.17.34`); mitigated by `cloak: "always"` + `cache-user-id: true`. If frequent 403s appear, add `proxy-url` (SOCKS5 residential proxy) to config.yaml

## Key `config.yaml` Options

| Option | Value | Effect |
|--------|-------|--------|
| `api-keys` | list | Bearer tokens accepted by the proxy |
| `strict-mode` | `false` | Prepend Claude Code prompt (required for OpenClaw) |
| `cloak` | `always` | Permanently impersonates Claude Code CLI to upstream (was `auto`, changed for safety) |
| `cache-user-id` | `true` | Reuses same user_id per API key — looks more human, reduces anomaly detection |
| `request-retry` | `3` | Auto-retry on failure |

`cloak` operates at the **message/prompt level** (injects Claude Code system prompt), not at the HTTP header level.

## Sensitive Files (gitignored)

- `auths/` — Claude OAuth tokens
- `logs/` — Proxy logs
