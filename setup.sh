#!/bin/bash
set -e
RED='\033[0;31m';GREEN='\033[0;32m';YELLOW='\033[1;33m';CYAN='\033[0;36m';NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║  Claude API Gateway - One-Click Setup    ║${NC}"
echo -e "${CYAN}║  CLIProxyAPI + Nginx SSL + Auth          ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════╝${NC}"

# --- Docker check ---
echo -e "${YELLOW}[1/6] Checking Docker...${NC}"
if ! command -v docker &>/dev/null; then
    echo -e "${CYAN}Installing Docker...${NC}"
    curl -fsSL https://get.docker.com | sh
    systemctl enable docker && systemctl start docker
fi
if ! docker compose version &>/dev/null; then
    echo -e "${RED}Docker Compose not found. Please install Docker Compose v2.${NC}" && exit 1
fi
echo -e "${GREEN}✓ Docker OK${NC}"

# --- Domain ---
echo -e "${YELLOW}[2/6] Domain Configuration${NC}"
read -p "Your domain (e.g. api.example.com): " DOMAIN
[ -z "$DOMAIN" ] && echo -e "${RED}Domain is required${NC}" && exit 1
sed -i "s|SETUP_DOMAIN|$DOMAIN|g" nginx/conf.d/proxy.conf admin/index.html
echo -e "${GREEN}✓ Domain: $DOMAIN${NC}"

# --- Auth Token ---
echo -e "${YELLOW}[3/6] API Auth Token${NC}"
read -p "Auth token (empty = auto-generate): " TOKEN
[ -z "$TOKEN" ] && TOKEN=$(openssl rand -hex 32) && echo -e "${GREEN}Auto-generated token${NC}"
sed -i "s|SETUP_AUTH_TOKEN|$TOKEN|g" nginx/conf.d/proxy.conf admin/index.html
echo "$TOKEN" > .auth_token && chmod 600 .auth_token
echo -e "${GREEN}✓ Token saved to .auth_token${NC}"

# --- Admin Password ---
echo -e "${YELLOW}[4/6] Admin Dashboard Password${NC}"
read -p "Admin password (empty = auto-generate): " ADMINPW
[ -z "$ADMINPW" ] && ADMINPW=$(openssl rand -hex 8) && echo -e "${GREEN}Auto-generated password${NC}"
BASIC=$(echo -n "admin:$ADMINPW" | base64)
sed -i "s|SETUP_ADMIN_BASIC|$BASIC|g" nginx/conf.d/proxy.conf
echo "admin:$ADMINPW" > .admin_creds && chmod 600 .admin_creds
echo -e "${GREEN}✓ Admin: admin / $ADMINPW${NC}"

# --- SSL Certificate Check ---
echo -e "${YELLOW}[*] Checking SSL certificates...${NC}"
if [ ! -f /etc/nginx/cert/cert.pem ] || [ ! -f /etc/nginx/cert/key.pem ]; then
    echo -e "${RED}SSL certificates not found at /etc/nginx/cert/${NC}"
    echo -e "${YELLOW}Please place your cert.pem and key.pem in /etc/nginx/cert/${NC}"
    echo -e "${YELLOW}Or edit docker-compose.yml to point to your certificate path.${NC}"
    read -p "Continue anyway? (y/N): " CONT
    [ "$CONT" != "y" ] && [ "$CONT" != "Y" ] && exit 1
fi
echo -e "${GREEN}✓ SSL certificates found${NC}"

# --- Claude OAuth Login ---
echo -e "${YELLOW}[5/6] Claude OAuth Login${NC}"
echo -e "${CYAN}A browser window will open for Claude login.${NC}"
echo -e "${CYAN}If running headless, copy the URL and open in your browser.${NC}"
echo ""
docker run --rm -it \
    -p 54545:54545 \
    -v "$(pwd)/config.yaml:/CLIProxyAPI/config.yaml" \
    -v "$(pwd)/auths:/root/.cli-proxy-api" \
    eceasy/cli-proxy-api:latest \
    /CLIProxyAPI/CLIProxyAPI --claude-login
echo -e "${GREEN}✓ OAuth tokens saved${NC}"

# --- Start Services ---
echo -e "${YELLOW}[6/6] Starting services...${NC}"
docker compose up -d
sleep 3
docker compose ps

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  Setup Complete!                                 ║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║  API Endpoint:  https://$DOMAIN/v1/              ${NC}"
echo -e "${GREEN}║  Admin Panel:   https://$DOMAIN/admin            ${NC}"
echo -e "${GREEN}║  Health Check:  https://$DOMAIN/health           ${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║  Credentials:                                    ${NC}"
echo -e "${GREEN}║    API Token:   cat .auth_token                  ${NC}"
echo -e "${GREEN}║    Admin Login: cat .admin_creds                 ${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║  Claude Code Usage:                              ${NC}"
echo -e "${GREEN}║    export ANTHROPIC_BASE_URL=https://$DOMAIN     ${NC}"
echo -e "${GREEN}║    export ANTHROPIC_API_KEY=\$(cat .auth_token)   ${NC}"
echo -e "${GREEN}║    claude                                        ${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║  OpenClaw (.openclaw/config.yaml):               ${NC}"
echo -e "${GREEN}║    gateway:                                      ${NC}"
echo -e "${GREEN}║      provider: openai                            ${NC}"
echo -e "${GREEN}║      base_url: https://$DOMAIN/v1                ${NC}"
echo -e "${GREEN}║      api_key: <your-auth-token>                  ${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║  Commands:                                       ${NC}"
echo -e "${GREEN}║    Logs:     docker compose logs -f               ${NC}"
echo -e "${GREEN}║    Restart:  docker compose restart               ${NC}"
echo -e "${GREEN}║    Stop:     docker compose down                  ${NC}"
echo -e "${GREEN}║    Re-auth:  ./reauth.sh                          ${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════╝${NC}"
