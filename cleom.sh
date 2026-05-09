#!/bin/bash
# =============================================================================
# cleom.sh — CLEOM Platform Management CLI
# =============================================================================
#
# Punto de entrada central para manejar el entorno local de CLEOM.
# Wrappea Docker Compose con comandos opinionados sobre el stack.
#
# Usage:
#   ./cleom.sh <command> [service] [options]
#
# Getting Started:
#   ./cleom.sh setup                  # First-time setup (clone, configure, build)
#   ./cleom.sh setup --ssh            # Setup forzando SSH clone
#   ./cleom.sh setup --gh             # Setup forzando GitHub CLI clone
#   ./cleom.sh setup --https          # Setup forzando HTTPS clone
#   ./cleom.sh doctor                 # Verifica prerequisitos y entorno
#
# Environment:
#   ./cleom.sh env                    # Muestra entorno actual
#   ./cleom.sh env staging            # Switch a staging .env
#   ./cleom.sh env production         # Switch a production .env
#
# Service Lifecycle:
#   ./cleom.sh status                 # Containers corriendo y puertos
#   ./cleom.sh logs [service] [-t N]  # Logs (follow o tail)
#   ./cleom.sh prettylogs [service]   # Pretty-print pino JSON logs
#   ./cleom.sh reload [service]       # Recreate containers (force-recreate)
#   ./cleom.sh restart [service]      # Restart containers
#   ./cleom.sh rebuild [service]      # Rebuild images y restart
#   ./cleom.sh fresh [service]        # Rebuild --no-cache
#   ./cleom.sh up [args]              # Start services
#   ./cleom.sh down [args]            # Stop y remove containers
#   ./cleom.sh stop [service]         # Stop services
#
# Maintenance:
#   ./cleom.sh flush                  # (stub) Flush Redis + recreate DBs
#   ./cleom.sh test                   # Health checks contra los servicios
#   ./cleom.sh webhook                # (stub) Tunnel ngrok — no aplica aún
#
# Aliases:
#   env → e | logs → l | prettylogs → pl | reload → r | rebuild → b
#   fresh → bf | status → s, ps | flush → clean | doctor → doc | webhook → wh
# =============================================================================

cd "$(dirname "$0")"

# Siempre cargar overrides de dev local (volume mounts, hot-reload commands)
export COMPOSE_FILE="docker-compose.yml:docker-compose.local.yml"

# Sumar nuevos servicios acá cuando entren al stack.
SERVICES="cleom-ui-landing cleom-ui-platform cleom-app-backend"

# ---------------------------------------------------------------------------
# Colors & formatting
# ---------------------------------------------------------------------------
BOLD='\033[1m'
DIM='\033[2m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
MAGENTA='\033[0;35m'
NC='\033[0m'

_step()    { echo -e "\n${BOLD}${CYAN}[$1/$2]${NC} ${BOLD}$3${NC}"; }
_ok()      { echo -e "  ${GREEN}✓${NC} $1"; }
_warn()    { echo -e "  ${YELLOW}!${NC} $1"; }
_err()     { echo -e "  ${RED}✗${NC} $1"; }
_info()    { echo -e "  ${DIM}$1${NC}"; }
_bullet()  { echo -e "  ${MAGENTA}▸${NC} $1"; }

_logo() {
    echo ""
    if [ -f assets/cleom-logo.txt ]; then
        echo -e "${BOLD}${MAGENTA}"
        cat assets/cleom-logo.txt
        echo -e "${NC}"
    fi
}

# Mostrar entorno activo en cualquier comando
_show_env() {
    if [ -f .env ]; then
        env_name=$(grep -m1 '^CLEOM_ENV=' .env 2>/dev/null | cut -d= -f2)
        if [ -n "$env_name" ]; then
            if [ "$env_name" = "production" ]; then
                echo -e "${RED}${BOLD}[env: production — DB de PRODUCCIÓN, cuidado con mutaciones]${NC}"
            else
                echo "[env: $env_name]"
            fi
        else
            echo "[env: unknown — missing CLEOM_ENV in .env]"
        fi
    else
        echo "[env: NOT SET — run ./cleom.sh env <staging|production>]"
    fi
}

_current_env() {
    grep -m1 '^CLEOM_ENV=' .env 2>/dev/null | cut -d= -f2
}

_available_envs() {
    for f in .env.*; do
        [ "$f" = ".env.example" ] && continue
        [ -f "$f" ] || continue
        echo "${f#.env.}"
    done
}

case "$1" in
    env|e)
        shift
        target="$1"
        if [ -z "$target" ]; then
            _show_env
            echo ""
            echo "Available environments:"
            for f in .env.*; do
                [ "$f" = ".env.example" ] && continue
                [ -f "$f" ] || continue
                name="${f#.env.}"
                if [ -f .env ] && diff -q "$f" .env >/dev/null 2>&1; then
                    echo "  $name  (active)"
                else
                    echo "  $name"
                fi
            done
            echo ""
            echo "Usage: ./cleom.sh env <staging|production>"
            exit 0
        fi

        env_file=".env.${target}"
        if [ ! -f "$env_file" ]; then
            echo "Error: $env_file not found."
            echo "Available: $(ls .env.* 2>/dev/null | grep -v .env.example | sed 's/.env.//g' | tr '\n' ' ')"
            exit 1
        fi

        if grep -q 'YOUR_.*_DB_PASSWORD' "$env_file"; then
            echo ""
            echo "WARNING: $env_file contains placeholder DB passwords."
            echo "Edit the file and replace YOUR_*_DB_PASSWORD with the real password."
            echo ""
            read -p "Continue anyway? [y/N] " confirm
            [ "$confirm" != "y" ] && [ "$confirm" != "Y" ] && exit 1
        fi

        if [ "$target" = "production" ]; then
            echo ""
            echo -e "${RED}${BOLD}WARNING:${NC} estás a punto de activar el entorno ${BOLD}production${NC}."
            echo "Tu Docker local va a apuntar a la DB de producción real. Cualquier"
            echo "mutación (signup, update, delete) impacta clientes reales."
            echo ""
            read -p "¿Seguro? Escribí 'yes' para confirmar: " prod_confirm
            if [ "$prod_confirm" != "yes" ]; then
                echo "Cancelado."
                exit 1
            fi
        fi

        cp "$env_file" .env
        echo "Switched to: $target"

        echo ""
        echo "Generating per-service env files..."
        ./generate-envs.sh
        echo ""

        if docker compose ps --status running -q 2>/dev/null | grep -q .; then
            read -p "Services are running. Recreate with new env? [y/N] " recreate
            if [ "$recreate" = "y" ] || [ "$recreate" = "Y" ]; then
                echo "Recreating services..."
                docker compose up -d --force-recreate $SERVICES
            else
                echo "Run './cleom.sh reload' when ready to apply."
            fi
        fi
        ;;

    logs|l)
        shift
        if [ -z "$1" ]; then
            docker compose logs -f $SERVICES
        elif [ "$1" = "-t" ]; then
            docker compose logs --tail="${2:-50}" $SERVICES
        else
            SERVICE="$1"; shift
            if [ "$1" = "-t" ]; then
                docker compose logs --tail="${2:-50}" "$SERVICE"
            else
                docker compose logs -f "$SERVICE"
            fi
        fi
        ;;

    prettylogs|pl)
        shift
        if ! command -v pino-pretty &>/dev/null; then
            echo "Installing pino-pretty..."
            npm install -g pino-pretty --silent
        fi
        if [ -z "$1" ]; then
            docker compose logs -f --no-log-prefix $SERVICES | pino-pretty --ignore pid,hostname --colorize
        else
            SERVICE="$1"; shift
            docker compose logs -f --no-log-prefix "$SERVICE" | pino-pretty --ignore pid,hostname --colorize
        fi
        ;;
    reload|r)
        shift
        if [ -z "$1" ]; then
            echo "Reloading all services..."
            docker compose up -d --force-recreate $SERVICES
        else
            echo "Reloading $@..."
            docker compose up -d --force-recreate "$@"
        fi
        ;;
    restart)
        shift
        if [ -z "$1" ]; then
            docker compose restart $SERVICES
        else
            docker compose restart "$@"
        fi
        ;;
    rebuild|b)
        shift
        if [ -z "$1" ]; then
            echo "Rebuilding all services..."
            docker compose up -d --build $SERVICES
        else
            echo "Rebuilding $@..."
            docker compose up -d --build "$@"
        fi
        ;;
    fresh|bf)
        shift
        if [ -z "$1" ]; then
            set -- $SERVICES
            echo "Rebuilding all (no cache, purging anonymous volumes)..."
        else
            echo "Rebuilding $@ (no cache, purging anonymous volumes)..."
        fi
        # rm -sfv: stop, force, drop volúmenes anónimos (node_modules, .next).
        # Volúmenes nombrados (postgres pgdata, etc.) se preservan.
        docker compose rm -sfv "$@" 2>/dev/null
        docker compose build --no-cache "$@"
        docker compose up -d "$@"
        ;;
    status|s|ps)
        _show_env
        docker compose ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"
        ;;
    up)
        shift
        docker compose up -d "$@"
        ;;
    down)
        shift
        docker compose down "$@"
        ;;
    stop)
        shift
        if [ -z "$1" ]; then
            docker compose stop $SERVICES
        else
            docker compose stop "$@"
        fi
        ;;
    flush|clean)
        shift
        # Stub — CLEOM aún no tiene Redis ni DB local. Cuando entren los backends,  stop app services, FLUSHALL en redis,
        # DROP/CREATE de la(s) DB(s), restart.
        _warn "flush: no stateful services to flush yet."
        _info "Cuando entren los backends (Redis / Postgres), implementar acá:"
        _info "  - docker compose exec redis redis-cli FLUSHALL"
        _info "  - DROP/CREATE DATABASE <db>"
        ;;
    test)
        shift
        echo "=== Health Checks ==="
        # Landing no expone /health — chequeamos GET / (200 OK)
        echo "  cleom-ui-landing:"
        status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3000 2>/dev/null)
        if [ "$status" = "200" ]; then
            echo -e "    ${GREEN}✓${NC} HTTP $status"
        else
            echo -e "    ${RED}✗${NC} HTTP ${status:-no-response}"
        fi
        echo "  cleom-ui-platform:"
        # /auth/login es público; /dashboard requiere sesión. Probamos /auth/login.
        status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3002/auth/login 2>/dev/null)
        if [ "$status" = "200" ]; then
            echo -e "    ${GREEN}✓${NC} HTTP $status"
        else
            echo -e "    ${RED}✗${NC} HTTP ${status:-no-response}"
        fi
        echo "  cleom-app-backend:"
        # /health expone status del backend Fastify y sus dependencias (Supabase).
        status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3001/health 2>/dev/null)
        if [ "$status" = "200" ]; then
            echo -e "    ${GREEN}✓${NC} HTTP $status"
        else
            echo -e "    ${RED}✗${NC} HTTP ${status:-no-response}"
        fi
        ;;
    doctor|doc)
        shift
        ./scripts/doctor.sh
        ;;
    setup)
        shift
        # Capturar flag de método de clone (--ssh, --gh, --https)
        CLONE_FLAG=""
        for arg in "$@"; do
            case "$arg" in
                --ssh|--gh|--https) CLONE_FLAG="$arg" ;;
            esac
        done
        _logo
        echo -e "${BOLD}  Platform Setup${NC}"
        echo -e "  ${DIM}─────────────────────────────────────${NC}"

        # ── Step 1: Clone sibling repos ──────────────────────────────────
        _step 1 5 "Cloning sibling repos"
        ./scripts/clone-repos.sh $CLONE_FLAG
        echo ""

        # ── Step 2: Install pre-commit hook ──────────────────────────────
        _step 2 5 "Installing pre-commit hook"
        ./scripts/install-hooks.sh

        # ── Step 3: Environment configuration ────────────────────────────
        _step 3 5 "Environment configuration"

        ENVS=($(_available_envs))
        CURRENT=$(_current_env)
        ENV_CHANGED=false

        if [ -f .env ] && [ -n "$CURRENT" ]; then
            _ok "Active environment: ${BOLD}${CURRENT}${NC}"

            if [ "${#ENVS[@]}" -gt 0 ]; then
                OTHER_ENVS=()
                for e in "${ENVS[@]}"; do
                    [ "$e" != "$CURRENT" ] && OTHER_ENVS+=("$e")
                done

                if [ "${#OTHER_ENVS[@]}" -gt 0 ]; then
                    echo ""
                    echo -e "  Other environments available:"
                    for e in "${OTHER_ENVS[@]}"; do
                        _bullet "$e"
                    done
                    echo ""
                    read -p "  Switch environment? Enter name or press Enter to keep [$CURRENT]: " switch_to
                    if [ -n "$switch_to" ]; then
                        if [ -f ".env.${switch_to}" ]; then
                            cp ".env.${switch_to}" .env
                            _ok "Switched to: ${BOLD}${switch_to}${NC}"
                            ENV_CHANGED=true
                        else
                            _err ".env.${switch_to} not found."
                            exit 1
                        fi
                    else
                        _info "Keeping ${CURRENT}"
                    fi
                fi
            fi
        elif [ "${#ENVS[@]}" -gt 0 ]; then
            ENV_CHANGED=true
            echo ""
            echo -e "  Found environment files from team lead:"
            for i in "${!ENVS[@]}"; do
                _bullet "${ENVS[$i]}"
            done
            echo ""

            if [ "${#ENVS[@]}" -eq 1 ]; then
                read -p "  Connect to ${ENVS[0]}? [Y/n]: " confirm
                if [ "$confirm" = "n" ] || [ "$confirm" = "N" ]; then
                    echo ""
                    _info "Place the correct .env.<environment> file in this directory,"
                    _info "then re-run: ${BOLD}./cleom.sh setup${NC}"
                    exit 0
                fi
                cp ".env.${ENVS[0]}" .env
                _ok "Activated: ${BOLD}${ENVS[0]}${NC}"
            else
                read -p "  Which environment? [${ENVS[*]}]: " target
                if [ -f ".env.${target}" ]; then
                    cp ".env.${target}" .env
                    _ok "Activated: ${BOLD}${target}${NC}"
                else
                    _err ".env.${target} not found."
                    exit 1
                fi
            fi
        else
            # No .env, no .env.* — usar .env.example como fallback para que
            # el setup no quede bloqueado en proyectos nuevos sin secretos.
            if [ -f .env.example ]; then
                _warn "No environment file found — bootstrapping from .env.example"
                cp .env.example .env
                _ok "Created .env from .env.example"
                _info "Editá .env con valores reales antes de exponer servicios públicamente."
                ENV_CHANGED=true
            else
                echo ""
                _err "No environment file found."
                echo ""
                _info "Get ${BOLD}.env.staging${NC}${DIM} (or .env.production) from your team lead${NC}"
                _info "and place it in this directory, then re-run:"
                echo ""
                echo -e "    ${BOLD}./cleom.sh setup${NC}"
                exit 1
            fi
        fi

        # ── Step 4: Generate per-service env files ───────────────────────
        _step 4 5 "Generating per-service env files"
        ./generate-envs.sh

        # ── Step 5: Build and start ──────────────────────────────────────
        _step 5 5 "Starting services"
        if docker compose ps --status running -q 2>/dev/null | grep -q .; then
            if [ "$ENV_CHANGED" = true ]; then
                _warn "Environment changed — recreating all services..."
                echo ""
                docker compose up -d --force-recreate
            else
                _info "Services are already running with ${BOLD}$(_current_env)${NC}${DIM} env."
                echo ""
                read -p "  Recreate all services? [y/N]: " rebuild
                if [ "$rebuild" = "y" ] || [ "$rebuild" = "Y" ]; then
                    docker compose up -d --force-recreate
                else
                    _info "Skipped — services left as-is."
                fi
            fi
        else
            _info "This will take a few minutes on first run."
            echo ""
            docker compose up -d --build
        fi

        echo ""
        echo -e "  ${GREEN}${BOLD}Setup complete!${NC}"
        echo -e "  ${DIM}─────────────────────────────────────${NC}"
        echo ""
        echo -e "  ${BOLD}Next steps:${NC}"
        _bullet "./cleom.sh status     ${DIM}— check service health${NC}"
        _bullet "./cleom.sh test       ${DIM}— run health checks${NC}"
        _bullet "./cleom.sh logs <svc> ${DIM}— follow service logs${NC}"
        _bullet "./cleom.sh doctor     ${DIM}— re-check prerequisites${NC}"
        echo ""
        ;;
    webhook|wh)
        shift
        # Stub — CLEOM no usa webhooks externos por ahora.
        _warn "webhook: not applicable — CLEOM no usa webhooks externos por ahora."
        _info "Cuando un backend lo necesite, implementar acá el tunnel ngrok"
        _info "y la actualización automática de CALLBACK_URL en .env."
        ;;
    *)
        echo "CLEOM Platform Management"
        echo ""
        echo "Usage: ./cleom.sh <command> [service] [options]"
        echo ""
        echo "Getting Started:"
        echo "  setup                     First-time setup (clone repos, configure, build)"
        echo "  doctor, doc               Check prerequisites and environment health"
        echo ""
        echo "Commands:"
        echo "  env, e [staging|production]  Switch environment (.env file)"
        echo "  logs, l [service] [-t N]     View logs (raw JSON)"
        echo "  prettylogs, pl [service]     View logs (pretty-printed)"
        echo "  reload, r [service]          Recreate containers"
        echo "  restart [service]            Restart without rebuilding"
        echo "  rebuild, b [service]         Rebuild and restart"
        echo "  fresh, bf [service]          Rebuild with --no-cache"
        echo "  status, s, ps                Container status"
        echo "  up [args]                    Start services"
        echo "  down [args]                  Stop and remove"
        echo "  stop [service]               Stop services"
        echo "  flush, clean                 (stub) Flush stateful services"
        echo "  test                         Run health checks"
        echo "  webhook, wh                  (stub) ngrok tunnel"
        echo ""
        echo "Services: $SERVICES"
        echo ""
        echo "Ports:"
        echo "  cleom-ui-landing:  3000"
        echo "  cleom-ui-platform: 3002"
        echo "  cleom-app-backend: 3001"
        ;;
esac
