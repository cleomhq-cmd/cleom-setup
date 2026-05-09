# cleom-setup

Docker Compose infrastructure para correr la plataforma CLEOM localmente.

## Reglas
- Docker corre local — usar `docker` directo, `localhost` para todas las URLs de servicios
- Todos los comandos del día a día pasan por `./cleom.sh` — no llamar a `docker compose` a mano salvo casos puntuales
- Las llaves se cargan vía `.env` raíz; cada servicio recibe solo lo que necesita vía `envs/<service>.env` (auto-generado)

## Servicios

| Service | Container | Port (ext) | Port (int) | Notas |
|---------|-----------|-----------|-----------|-------|
| cleom-ui-landing | cleom-ui-landing | 3000 | 3000 | Next.js landing (sin backend propio) |
| cleom-ui-platform | cleom-ui-platform | 3002 | 3002 | Next.js dashboard post-login + Supabase Auth |
| cleom-app-backend | cleom-app-backend | 3001 | 3001 | Fastify + Supabase. Apunta a Supabase Cloud (no Postgres local) |

> Diseñado para escalar: frontends y backends adicionales se suman siguiendo el mismo patrón. Ver "Cómo sumar un servicio nuevo".

## Cómo sumar un servicio nuevo

1. **Clonar el repo** como hermano de `cleom-setup`: `../cleom-<nombre>`
2. **Sumar al Dockerfile**: crear `dockerfiles/cleom-<nombre>.Dockerfile`
3. **Sumar al compose**: agregar bloque `service` en `docker-compose.yml` (y override de hot-reload en `docker-compose.local.yml` si aplica)
4. **Sumar a la lista de servicios**:
   - `cleom.sh` → variable `SERVICES`
   - `logs.sh` → variable `SERVICES`
   - `scripts/clone-repos.sh` → variable `REPOS`
   - `scripts/doctor.sh` → variable `REPOS`
5. **Sumar a generate-envs**: `generate-envs.py` → dict `SERVICES`. Si el servicio espera nombres distintos para vars compartidas, sumar a `VAR_MAP`. Si necesita URLs Docker-internas, sumar a `DOCKER_OVERRIDES`.
6. **Sumar al test**: `cleom.sh` caso `test)` — agregar el health check del nuevo servicio
7. **Si tiene secretos críticos**: sumar a `CRITICAL_KEYS` en `generate-envs.py` y en `scripts/doctor.sh`

## Cuando entren backends + Postgres/Redis

- Descomentar los bloques `postgres` y `redis` en `docker-compose.yml`
- Descomentar las vars `POSTGRES_*` en `.env.example`
- Editar `infra/postgres/init.sql` con las DBs reales
- Implementar el comando `flush`
- Sumar a `dependencies` de los backends: `postgres: condition: service_healthy`

## Env files

- `.env.example` — committeado, documenta todas las llaves con placeholders
- `.env.staging`, `.env.production` — NO committeados, vienen del team lead
- `.env` — copia activa, generada por `./cleom.sh env <target>`
- `envs/*.env` — generados por `generate-envs.py`, NO committeados

## Pre-commit hook

Bloquea commits con patrones de secretos comunes (OpenAI, Anthropic, JWT, Supabase URLs).
Se instala con `./scripts/install-hooks.sh` (parte del `setup`).
