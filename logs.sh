#!/bin/bash
# =============================================================================
# logs.sh — View Docker Compose logs for CLEOM services
# =============================================================================
#
# Wrapper de conveniencia sobre `docker compose logs`. Sigue todos los servicios
# de la plataforma por default, o uno específico si se pasa.
#
# Usage:
#   ./logs.sh                  # Follow todos los servicios
#   ./logs.sh -t [N]           # Última N líneas (default: 50)
#   ./logs.sh <service>        # Follow un servicio
#   ./logs.sh <service> -t [N] # Última N líneas de un servicio
#
# Nota: preferir `./cleom.sh logs` que provee la misma funcionalidad
#       más prettylogs (pl) para output legible de pino JSON.
# =============================================================================
cd "$(dirname "$0")"
SERVICES="cleom-ui-landing cleom-ui-platform cleom-app-backend"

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
