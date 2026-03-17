# Claude API Gateway

Turn your Claude Code Max subscription into a self-hosted API gateway, supporting both OpenAI and Anthropic API formats.

## Architecture

```
Client → CLIProxyAPI (:8317) → Claude API
```

- **CLIProxyAPI** ([router-for-me/CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI)) — Go proxy that holds your Claude OAuth tokens, translates OpenAI ↔ Anthropic formats, and impersonates Claude Code CLI to upstream
- No Nginx — authentication is handled via `api-keys` in `config.yaml`

## Features

- **Dual API Format** — OpenAI (`/v1/chat/completions`) and Anthropic (`/v1/messages`) compatible
- **Bearer Token Auth** — configured via `api-keys` in `config.yaml`
- **SSE Streaming** — full streaming support
- **Anti-detection** — `cloak: "always"` + `cache-user-id: true` to minimize ban risk
- **Docker Compose** — single container deployment

## Prerequisites

- Linux server with Docker + Docker Compose v2
- Claude Code Max subscription

## Deployment

### 1. Create directories and upload files

```bash
ssh your-server "mkdir -p /opt/claude-proxy/auths /opt/claude-proxy/logs"
scp config.yaml docker-compose.yml reauth.sh your-server:/opt/claude-proxy/
```

### 2. Generate an API key and add to config.yaml

```bash
openssl rand -hex 32
```

Edit `config.yaml`:
```yaml
api-keys:
  - "your-generated-key"
```

### 3. Claude OAuth Login (headless VPS)

The login flow opens a browser callback to `localhost:54545`. Use an SSH tunnel:

**Step 1 — Start login container on VPS:**
```bash
ssh your-server "cd /opt/claude-proxy && sudo docker run --rm \
  -p 54545:54545 \
  -v \"\$(pwd)/config.yaml:/CLIProxyAPI/config.yaml\" \
  -v \"\$(pwd)/auths:/root/.cli-proxy-api\" \
  eceasy/cli-proxy-api:latest \
  /CLIProxyAPI/CLIProxyAPI --claude-login > /tmp/oauth-out.txt 2>&1 &
sleep 8 && cat /tmp/oauth-out.txt"
```

**Step 2 — In a new local terminal, open the SSH tunnel:**
```bash
ssh -L 54545:127.0.0.1:54545 your-server
```

**Step 3 — Visit the printed URL in browser.** Token saves to `auths/` automatically.

**Step 4 — Start the service:**
```bash
ssh your-server "cd /opt/claude-proxy && sudo docker compose up -d"
```

### 4. Verify

```bash
curl http://your-server:8317/v1/models \
  -H "Authorization: Bearer YOUR_TOKEN"
```

## Client Configuration

### Claude Code

```bash
export ANTHROPIC_BASE_URL=http://your-server:8317
export ANTHROPIC_API_KEY=YOUR_TOKEN
export CLAUDE_CODE_ATTRIBUTION_HEADER=0
claude
```

### OpenClaw (`~/.openclaw/config.yaml`)

```yaml
gateway:
  provider: openai
  base_url: http://your-server:8317/v1
  api_key: YOUR_TOKEN
  model: claude-sonnet-4-6
```

### Python (OpenAI SDK)

```python
from openai import OpenAI
client = OpenAI(base_url="http://your-server:8317/v1", api_key="YOUR_TOKEN")
response = client.chat.completions.create(
    model="claude-sonnet-4-6",
    messages=[{"role": "user", "content": "Hello!"}]
)
```

### Python (Anthropic SDK)

```python
import anthropic
client = anthropic.Anthropic(base_url="http://your-server:8317", api_key="YOUR_TOKEN")
message = client.messages.create(
    model="claude-sonnet-4-6",
    max_tokens=1024,
    messages=[{"role": "user", "content": "Hello!"}]
)
```

## Available Models

Depends on your Claude Code Max subscription. Verified working:

| Model ID | Notes |
|----------|-------|
| `claude-sonnet-4-6` | Latest Sonnet |
| `claude-opus-4-6` | Latest Opus |
| `claude-opus-4-5-20251101` | Opus 4.5 |
| `claude-haiku-4-5-20251001` | Haiku 4.5 |

## Configuration (`config.yaml`)

| Option | Value | Effect |
|--------|-------|--------|
| `api-keys` | list | Bearer tokens accepted by the proxy |
| `claude.strict-mode` | `false` | Prepend Claude Code prompt (required for OpenClaw compatibility) |
| `claude.cloak` | `always` | Permanently impersonate Claude Code CLI to upstream |
| `claude.cache-user-id` | `true` | Reuse same user_id per API key (reduces anomaly detection) |
| `request-retry` | `3` | Auto-retry on upstream failure |
| `proxy-url` | `""` | Optional SOCKS5/HTTP proxy for outbound requests (helps with datacenter IP detection) |

## Common Operations

```bash
# Update config and restart
scp config.yaml your-server:/opt/claude-proxy/config.yaml
ssh your-server "cd /opt/claude-proxy && sudo docker compose restart cliproxy"

# View logs
ssh your-server "cd /opt/claude-proxy && sudo docker compose logs -f"

# Refresh OAuth token (when Claude session expires)
ssh your-server "cd /opt/claude-proxy && ./reauth.sh"

# Service status
ssh your-server "cd /opt/claude-proxy && sudo docker compose ps"
```

## Known Limitations

- **Tool Search disabled** — Claude Code checks `ANTHROPIC_BASE_URL == api.anthropic.com` client-side; cannot be bypassed with a third-party proxy
- **HTTP only** — if ports 80/443 are occupied, use CLIProxyAPI's built-in TLS (`tls.enable: true` in `config.yaml`) with a self-signed cert. Do NOT use Cloudflare Quick Tunnel — it does not support SSE, which breaks streaming

## Account Safety

- **ToS**: Using OAuth tokens outside the official Claude Code CLI violates Anthropic's terms (as of Feb 2026)
- **Actual risk for single-user self-hosted**: Low — no documented account terminations for this use case
- **High risk**: Sharing the relay with multiple users, high-volume automated loops
- `cloak: "always"` + `cache-user-id: true` are the main mitigations already configured
- If frequent 403 errors appear, add `proxy-url` pointing to a residential SOCKS5 proxy

## Sensitive Files (gitignored)

- `auths/` — Claude OAuth tokens
- `logs/` — Proxy logs

## Credits

- [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) — Claude OAuth proxy (Go), Docker image: `eceasy/cli-proxy-api`

## License

MIT
