#!/bin/bash
# =============================================================================
# generate-envs.sh — Generate per-service .env files from the root .env
# =============================================================================
#
# Thin wrapper que delega a generate-envs.py por portabilidad
# (bash 3.x de macOS no soporta arrays asociativos).
#
# Lee el .env raíz y lo divide en archivos individuales bajo envs/
# (p.ej. envs/cleom-ui-landing.env), de manera que cada servicio Docker Compose
# solo recibe las variables que necesita.
#
# Usage:
#   ./generate-envs.sh
#
# Llamado automáticamente por:
#   ./cleom.sh env <environment>
#   ./cleom.sh setup
#
# Prerequisitos:
#   - python3
#   - .env válido en la raíz del proyecto
#
# Output:
#   envs/*.env — uno por servicio
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"
exec python3 generate-envs.py "$@"
