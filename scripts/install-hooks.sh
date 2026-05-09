#!/bin/bash
# =============================================================================
# install-hooks.sh — Install git pre-commit hook for secret detection
# =============================================================================
#
# Crea un hook pre-commit en .git/hooks/ que escanea cambios staged buscando
# patrones comunes de secretos antes de permitir un commit. Previene commits
# accidentales de API keys, tokens y URLs de DB.
#
# Patrones detectados:
#   - OpenAI API keys          (sk-proj-...)
#   - Anthropic API keys       (sk-ant-api...)
#   - JWT tokens               (eyJhbGciOi...)
#   - LangSmith API keys       (lsv2_pt_...)
#   - Supabase DB URLs         (postgresql+asyncpg://postgres.*)
#
# Usage:
#   ./scripts/install-hooks.sh
#   ./cleom.sh setup           # corre este script como parte del setup
#
# Para bypass (solo falsos positivos):
#   git commit --no-verify
#
# Idempotente — safe correr varias veces.
# =============================================================================

set -e
cd "$(dirname "$0")/.."

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

HOOK_FILE=".git/hooks/pre-commit"

if [ ! -d .git ]; then
    echo -e "  ${RED}✗${NC} Not a git repository."
    exit 1
fi

mkdir -p .git/hooks

cat > "$HOOK_FILE" << 'HOOK'
#!/bin/bash
# CLEOM pre-commit hook — bloquea commits con patrones de secretos.

PATTERNS=(
    'sk-proj-[A-Za-z0-9_-]{20,}'      # OpenAI API keys
    'sk-ant-api[A-Za-z0-9_-]{20,}'     # Anthropic API keys
    'eyJhbGciOi'                        # JWT tokens (Supabase, etc.)
    'lsv2_pt_[a-f0-9]{20,}'            # LangSmith API keys
    'postgresql\+asyncpg://postgres\.'  # Supabase direct DB URLs
    'postgresql://postgres\.[a-z]'      # Supabase DB URLs (non-async)
)

# Solo escanear archivos staged, excluir el script del propio hook
STAGED=$(git diff --cached --name-only --diff-filter=ACMR 2>/dev/null | grep -v 'scripts/install-hooks\.sh')
[ -z "$STAGED" ] && exit 0

FAILED=0
for pattern in "${PATTERNS[@]}"; do
    MATCHES=$(git diff --cached -U0 -- $STAGED | grep -E "$pattern" 2>/dev/null || true)
    if [ -n "$MATCHES" ]; then
        if [ "$FAILED" -eq 0 ]; then
            echo ""
            echo "🚫 BLOCKED: Staged changes contain secret patterns."
            echo ""
        fi
        echo "  Pattern: $pattern"
        echo "$MATCHES" | head -3 | sed 's/^/    /'
        echo ""
        FAILED=1
    fi
done

if [ "$FAILED" -ne 0 ]; then
    echo "Remove secrets from staged files before committing."
    echo "If this is a false positive, use: git commit --no-verify"
    exit 1
fi
HOOK

chmod +x "$HOOK_FILE"
echo -e "  ${GREEN}✓${NC} Pre-commit hook installed"
