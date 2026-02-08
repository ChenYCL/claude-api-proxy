# Claude API Gateway

Turn your Claude Code Max subscription into a self-hosted API gateway with Bearer token authentication, supporting both OpenAI and Anthropic API formats.

## Features

- **Dual API Format** — OpenAI (`/v1/chat/completions`) and Anthropic (`/v1/messages`) compatible
- **Bearer Token Auth** — Secure API access with configurable tokens
- **Multi-Client Support** — Works with Claude Code, OpenClaw, and any OpenAI-compatible client
- **SSL/TLS** — Nginx reverse proxy with HTTPS (Cloudflare / Let's Encrypt / custom certs)
- **Admin Dashboard** — Web-based monitoring panel with Basic Auth
- **SSE Streaming** — Full streaming support for real-time responses
- **Rate Limiting** — Built-in request rate limiting (10 req/s per IP)
- **Docker Compose** — One-command deployment

## Architecture

```
Client Request
     │
     ▼
┌─────────┐     ┌──────────────┐
│  Nginx  │────▶│  CLIProxyAPI  │────▶ Claude API
│ (SSL +  │     │  (Go proxy)   │
│  Auth)  │     │  Port 8317    │
└─────────┘     └──────────────┘
 Port 443
```

- **Nginx** — SSL termination, authentication, rate limiting, static admin page
- **CLIProxyAPI** — Claude OAuth proxy with OpenAI-compatible API translation

## Available Models

| Model | ID | Format |
|-------|-----|--------|
| Claude Sonnet 4 | `claude-sonnet-4-20250514` | OpenAI / Anthropic |
| Claude Opus 4.5 | `claude-opus-4-5-20251101` | OpenAI / Anthropic |
| Claude Opus 4.6 | `claude-opus-4-6` | OpenAI / Anthropic |

## Quick Start

### Prerequisites

- Linux server (Ubuntu 20.04+ recommended)
- Domain name with DNS pointed to your server
- SSL certificate (`cert.pem` + `key.pem`) — e.g. from Cloudflare Origin CA
- Claude Code Max subscription ($200/mo)

### 1. Clone & Setup

```bash
git clone https://github.com/YOUR_USERNAME/YOUR_REPO.git
cd YOUR_REPO
chmod +x setup.sh reauth.sh
```

### 2. Place SSL Certificates

```bash
# Default path expected by docker-compose.yml
sudo mkdir -p /etc/nginx/cert
sudo cp your-cert.pem /etc/nginx/cert/cert.pem
sudo cp your-key.pem /etc/nginx/cert/key.pem
```

> To use a different path, edit the volume mount in `docker-compose.yml`.

### 3. Run Setup

```bash
sudo ./setup.sh
```

The setup wizard will:
1. Check/install Docker
2. Configure your domain
3. Generate or set API auth token
4. Generate or set admin password
5. Open Claude OAuth login in browser
6. Start all services

### 4. Verify

```bash
# Health check
curl https://your-domain.com/health

# Test API (OpenAI format)
curl https://your-domain.com/v1/chat/completions \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"model":"claude-sonnet-4-20250514","messages":[{"role":"user","content":"hello"}],"max_tokens":100}'
```

## Client Configuration

### Claude Code

```bash
export ANTHROPIC_BASE_URL=https://your-domain.com
export ANTHROPIC_API_KEY=YOUR_TOKEN
claude
```

### OpenClaw

Add to `~/.openclaw/config.yaml`:

```yaml
gateway:
  provider: openai
  base_url: https://your-domain.com/v1
  api_key: YOUR_TOKEN
  model: claude-sonnet-4-20250514
```

### Python (OpenAI SDK)

```python
from openai import OpenAI

client = OpenAI(
    base_url="https://your-domain.com/v1",
    api_key="YOUR_TOKEN"
)

response = client.chat.completions.create(
    model="claude-sonnet-4-20250514",
    messages=[{"role": "user", "content": "Hello!"}]
)
print(response.choices[0].message.content)
```

### Python (Anthropic SDK)

```python
import anthropic

client = anthropic.Anthropic(
    base_url="https://your-domain.com",
    api_key="YOUR_TOKEN"
)

message = client.messages.create(
    model="claude-sonnet-4-20250514",
    max_tokens=1024,
    messages=[{"role": "user", "content": "Hello!"}]
)
print(message.content[0].text)
```

## Admin Dashboard

Access at `https://your-domain.com/admin`

- Login with the admin credentials from setup (stored in `.admin_creds`)
- View proxy status, available models, and connection examples
- Auto-refreshes every 60 seconds

## File Structure

```
├── docker-compose.yml      # Service definitions
├── config.yaml             # CLIProxyAPI configuration
├── setup.sh                # Interactive setup wizard
├── reauth.sh               # OAuth token refresh script
├── nginx/
│   ├── nginx.conf          # Nginx main config
│   └── conf.d/
│       └── proxy.conf      # Routing, auth, proxy rules
├── admin/
│   └── index.html          # Admin dashboard (single-page)
├── auths/                  # OAuth tokens (auto-created, gitignored)
├── logs/                   # Proxy logs (auto-created, gitignored)
└── .gitignore
```

## Configuration

### Adding Multiple API Users

Edit `nginx/conf.d/proxy.conf` — add tokens to both `map` blocks:

```nginx
map $http_authorization $auth_token_valid {
    default                     0;
    "Bearer YOUR_MAIN_TOKEN"    1;
    "Bearer user_b_token"       1;
    "Bearer user_c_token"       1;
}

map $http_x_api_key $apikey_valid {
    default              0;
    "YOUR_MAIN_TOKEN"    1;
    "user_b_token"       1;
    "user_c_token"       1;
}
```

Then reload: `docker compose exec nginx nginx -s reload`

### Custom SSL Certificate Path

Edit `docker-compose.yml`:

```yaml
volumes:
  - /your/cert/path:/etc/nginx/ssl:ro
```

### CLIProxyAPI Options

Edit `config.yaml`:

| Option | Default | Description |
|--------|---------|-------------|
| `strict-mode` | `false` | `true` = require Claude Code system prompt; `false` = auto-prepend |
| `cloak` | `auto` | Identity masking: `auto`, `always`, `never` |
| `request-retry` | `3` | Auto-retry on failure |
| `streaming-keep-alive` | `30` | SSE keepalive interval (seconds) |

## Common Operations

```bash
# View logs
docker compose logs -f

# Restart all services
docker compose restart

# Stop all services
docker compose down

# Refresh OAuth token (when expired)
./reauth.sh

# Check service status
docker compose ps

# Reload nginx config (after editing proxy.conf)
docker compose exec nginx nginx -s reload

# View saved credentials
cat .auth_token      # API token
cat .admin_creds     # Admin username:password
```

## Troubleshooting

### OAuth Token Expired
```bash
./reauth.sh
```

### Port 80/443 Already in Use
```bash
# Stop host nginx
sudo systemctl stop nginx
sudo systemctl disable nginx
# Then restart
docker compose up -d
```

### Admin Page Not Loading
Ensure the admin directory is correctly mounted. Check nginx logs:
```bash
docker compose logs nginx
```

### "Unauthorized" Error
Verify your token matches what's in `nginx/conf.d/proxy.conf` and `.auth_token`.

### OpenClaw Compatibility Issues
Ensure `config.yaml` has:
```yaml
claude:
  strict-mode: false
  cloak: "auto"
```

## Security Notes

- **Never commit** `.auth_token`, `.admin_creds`, or `auths/` to git
- The `.gitignore` is pre-configured to exclude sensitive files
- API tokens are validated at the Nginx layer before reaching CLIProxyAPI
- Admin dashboard uses Basic Auth for API calls (login credentials)
- All HTTP traffic is redirected to HTTPS

## Credits

- [CLIProxyAPI](https://github.com/nicepkg/cli-proxy-api) — Claude OAuth proxy (Go)
- [Nginx](https://nginx.org/) — Reverse proxy & SSL termination

## License

MIT
