#!/bin/bash
# Re-authenticate Claude OAuth (when token expires)
set -e
RED='\033[0;31m';GREEN='\033[0;32m';CYAN='\033[0;36m';NC='\033[0m'

echo -e "${CYAN}Re-authenticating Claude OAuth...${NC}"

echo -e "${CYAN}[1/3] Stopping proxy...${NC}"
docker compose stop cliproxy

echo -e "${CYAN}[2/3] Starting OAuth login...${NC}"
docker run --rm -it \
    -p 54545:54545 \
    -v "$(pwd)/config.yaml:/CLIProxyAPI/config.yaml" \
    -v "$(pwd)/auths:/root/.cli-proxy-api" \
    eceasy/cli-proxy-api:latest \
    /CLIProxyAPI/CLIProxyAPI --claude-login

echo -e "${CYAN}[3/3] Restarting proxy...${NC}"
docker compose up -d cliproxy

echo -e "${GREEN}✓ Done! OAuth token refreshed.${NC}"
