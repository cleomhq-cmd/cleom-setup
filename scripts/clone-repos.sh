#!/bin/bash
# =============================================================================
# clone-repos.sh — Clone all CLEOM sibling repos from GitHub
# =============================================================================
#
# Clona los repos de la plataforma CLEOM desde la org cleomhq-cmd al directorio
# padre (../ relativo a cleom-setup). Repos que ya existen localmente se saltean.
#
# Método de clonado auto-detectado en este orden:
#   1. GitHub CLI (gh) — si está instalado y autenticado
#   2. SSH — si la key SSH se autentica contra GitHub
#   3. HTTPS — fallback (puede pedir credenciales)
#
# Usage:
#   ./scripts/clone-repos.sh              # Auto-detect
#   ./scripts/clone-repos.sh --ssh        # Forzar SSH
#   ./scripts/clone-repos.sh --gh         # Forzar GitHub CLI
#   ./scripts/clone-repos.sh --https      # Forzar HTTPS
#   ./cleom.sh setup [--ssh|--gh|--https] # Corre este script como parte del setup
#
# Repos: agregar nuevos a REPOS cuando se sumen al stack.
#
# Exit codes:
#   0 — completado (incluso si algunos repos fallaron)
#   1 — argumentos inválidos
# =============================================================================

set -eo pipefail
cd "$(dirname "$0")/../.."

ORG="cleomhq-cmd"
REPOS="cleom-ui-landing cleom-ui-platform cleom-app-backend"
# Cuando entren más apps, sumar acá:
# REPOS="cleom-ui-landing cleom-ui-platform cleom-app-backend cleom-ui-admin cleom-worker"

GREEN='\033[0;32m'
RED='\033[0;31m'
DIM='\033[2m'
NC='\033[0m'

# Pedir host alias SSH (configurado en ~/.ssh/config)
read -rp "  SSH host alias for GitHub [github.com]: " PATH_KEY
PATH_KEY=${PATH_KEY:-github.com}

# Parse arguments
FORCE_METHOD=""
for arg in "$@"; do
    case "$arg" in
        --ssh)   FORCE_METHOD="ssh" ;;
        --gh)    FORCE_METHOD="gh" ;;
        --https) FORCE_METHOD="https" ;;
        *)       echo "Unknown option: $arg"; echo "Usage: $0 [--ssh|--gh|--https]"; exit 1 ;;
    esac
done

# Detectar o usar método forzado
if [ -n "$FORCE_METHOD" ]; then
    CLONE_CMD="$FORCE_METHOD"
    echo -e "  ${DIM}Using ${CLONE_CMD} (forced)${NC}"
elif command -v gh &>/dev/null && gh auth status &>/dev/null 2>&1; then
    CLONE_CMD="gh"
    echo -e "  ${DIM}Using GitHub CLI (gh)${NC}"
elif ssh -T git@${PATH_KEY} 2>&1 | grep -q "successfully authenticated"; then
    CLONE_CMD="ssh"
    echo -e "  ${DIM}Using SSH${NC}"
else
    CLONE_CMD="https"
    echo -e "  ${DIM}Using HTTPS (you may be prompted for credentials)${NC}"
fi

echo ""
CLONED=0
SKIPPED=0
FAILED=0

for repo in $REPOS; do
    if [ -d "$repo" ]; then
        echo -e "  ${GREEN}✓${NC} $repo ${DIM}(already cloned)${NC}"
        SKIPPED=$((SKIPPED+1))
        continue
    fi

    echo -e "  ⬇ Cloning $repo..."
    CLONE_OK=true
    case "$CLONE_CMD" in
        gh)    gh repo clone "$ORG/$repo" "$repo" -- --quiet || CLONE_OK=false ;;
        ssh)   git clone --quiet "git@${PATH_KEY}:$ORG/$repo.git" "$repo" || CLONE_OK=false ;;
        https) git clone --quiet "https://github.com/$ORG/$repo.git" "$repo" || CLONE_OK=false ;;
    esac

    if $CLONE_OK; then
        echo -e "  ${GREEN}✓${NC} $repo"
        CLONED=$((CLONED+1))
    else
        echo -e "  ${RED}✗${NC} $repo ${DIM}(failed, skipping)${NC}"
        FAILED=$((FAILED+1))
    fi
done

echo ""
echo -e "  ${DIM}Cloned: $CLONED, Skipped: $SKIPPED, Failed: $FAILED${NC}"
