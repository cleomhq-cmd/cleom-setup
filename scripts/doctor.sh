#!/bin/bash
# =============================================================================
# doctor.sh — Check prerequisites and environment health for CLEOM Platform
# =============================================================================
#
# Corre una serie de diagnósticos para verificar que el entorno local de
# desarrollo está bien configurado. Reporta pass/warn/fail por chequeo.
#
# Chequeos:
#   1. Tools          — docker, docker compose v2, python3, git
#   2. Sibling repos  — todos los repos clonados en ../
#   3. Environment    — .env existe, CLEOM_ENV seteado, llaves críticas configuradas
#   4. Per-service    — envs/*.env files generados
#   5. Security       — pre-commit hook instalado
#
# Usage:
#   ./scripts/doctor.sh
#   ./cleom.sh doctor
#   ./cleom.sh doc
#
# Exit codes:
#   0 — todo pasó (warnings ok)
#   1 — uno o más checks fallaron
# =============================================================================

set -e
cd "$(dirname "$0")/.."

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

PASS=0
WARN=0
FAIL=0

pass()  { echo -e "  ${GREEN}✓${NC} $1"; PASS=$((PASS+1)); }
warn()  { echo -e "  ${YELLOW}!${NC} $1"; WARN=$((WARN+1)); }
fail()  { echo -e "  ${RED}✗${NC} $1"; FAIL=$((FAIL+1)); }

# ---------------------------------------------------------------------------
# 1. Tools
# ---------------------------------------------------------------------------
echo "Tools"
command -v docker &>/dev/null  && pass "docker"  || fail "docker — install from https://docs.docker.com/get-docker/"
command -v python3 &>/dev/null && pass "python3"  || fail "python3 — required for env generation"
command -v git &>/dev/null     && pass "git"       || fail "git"

if docker compose version &>/dev/null 2>&1; then
    pass "docker compose v2"
else
    fail "docker compose v2 — upgrade Docker Desktop or install compose plugin"
fi

if docker info &>/dev/null 2>&1; then
    pass "docker daemon running"
else
    fail "docker daemon not running — start Docker Desktop"
fi
echo ""

# ---------------------------------------------------------------------------
# 2. Sibling repos
# ---------------------------------------------------------------------------
echo "Sibling repos (../)"
REPOS="cleom-ui-landing cleom-ui-platform cleom-app-backend"
# Cuando entren más apps, sumar acá (mantener sincronizado con clone-repos.sh).
for repo in $REPOS; do
    if [ -d "../$repo" ]; then
        pass "$repo"
    else
        fail "$repo — run ./scripts/clone-repos.sh or ./cleom.sh setup"
    fi
done
echo ""

# ---------------------------------------------------------------------------
# 3. Environment
# ---------------------------------------------------------------------------
echo "Environment"
if [ -f .env ]; then
    pass ".env file exists"

    env_name=$(grep -m1 '^CLEOM_ENV=' .env 2>/dev/null | cut -d= -f2)
    if [ -n "$env_name" ]; then
        pass "CLEOM_ENV=$env_name"
        if [ "$env_name" = "production" ]; then
            warn "CLEOM_ENV=production — Docker local apunta a la DB de PRODUCCIÓN."
            warn "Toda mutación impacta clientes reales. Usar solo para debug puntual."
            warn "Cambiar a staging con: ./cleom.sh env staging"
        fi
    else
        warn "CLEOM_ENV not set in .env"
    fi

    # Llaves críticas para que los servicios actuales funcionen.
    CRITICAL_KEYS="SUPABASE_URL SUPABASE_KEY DATABASE_URL"
    for key in $CRITICAL_KEYS; do
        val=$(grep -m1 "^${key}=" .env 2>/dev/null | cut -d= -f2-)
        if [ -z "$val" ]; then
            fail "$key is empty"
        elif echo "$val" | grep -qE '(YOUR_|your_|sk-\.\.\.|PASSWORD|PROJECT_REF)'; then
            fail "$key has placeholder value"
        else
            pass "$key configured"
        fi
    done
else
    fail ".env file missing — get .env.staging from team lead and run ./cleom.sh env staging"
fi
echo ""

# ---------------------------------------------------------------------------
# 4. Per-service env files
# ---------------------------------------------------------------------------
echo "Per-service env files (envs/)"
if [ -d envs ] && ls envs/*.env &>/dev/null 2>&1; then
    count=$(ls envs/*.env 2>/dev/null | wc -l | tr -d ' ')
    pass "$count service env files generated"
else
    warn "envs/ not generated yet — run ./cleom.sh env <staging|production>"
fi
echo ""

# ---------------------------------------------------------------------------
# 5. Pre-commit hook
# ---------------------------------------------------------------------------
echo "Security"
if [ -x .git/hooks/pre-commit ] && grep -q 'secret patterns' .git/hooks/pre-commit 2>/dev/null; then
    pass "pre-commit hook installed"
else
    warn "pre-commit hook not installed — run ./scripts/install-hooks.sh"
fi
echo ""

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo "---"
echo -e "Results: ${GREEN}$PASS passed${NC}, ${YELLOW}$WARN warnings${NC}, ${RED}$FAIL failed${NC}"
if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Fix the failures above, then re-run: ./cleom.sh doctor"
    exit 1
fi
