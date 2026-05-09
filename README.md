# CLEOM Setup

Docker Compose infrastructure para correr la plataforma CLEOM localmente. Hoy levanta `cleom-ui-landing`; diseñado para sumar 2 frontends + 2 backends adicionales sin reescribir el CLI.

## Prerequisitos

- [Docker Desktop](https://docs.docker.com/get-docker/) (incluye Docker Compose v2)
- Python 3
- Git

## Getting Started

### 1. Clonar este repo

```bash
git clone git@github.com:cleomhq-cmd/cleom-setup.git
cd cleom-setup
```

### 2. Pedir el archivo de entorno (opcional)

Pedile al team lead el `.env.staging` y dejalo en este directorio. Si todavía no existen secretos compartidos, `./cleom.sh setup` arma un `.env` desde `.env.example` para que la landing arranque local-only.

> **Seguridad:** los archivos `.env.*` nunca se committean. El pre-commit hook bloquea cualquier intento de commit con secretos.

### 3. Correr setup

```bash
./cleom.sh setup
```

Esto:
- Clona los repos hermanos desde la org `cleomhq-cmd` (hoy: `cleom-ui-landing`)
- Instala el pre-commit hook (anti-leak de secretos)
- Activa el entorno y genera los archivos `envs/*.env`
- Buildea y levanta los containers

### Verificar

```bash
./cleom.sh status    # Health de containers
./cleom.sh test      # HTTP health checks
./cleom.sh doctor    # Chequeo completo de entorno
```

## Servicios

| Container | Port | Descripción | Depende de |
|-----------|------|-------------|------------|
| cleom-ui-landing | 3000 | Landing pública (Next.js 16) | — |

(Cuando entren los frontends/backends adicionales se listan acá.)

## CLI Reference

```bash
./cleom.sh <command> [service] [options]
```

### Getting Started

| Command | Descripción |
|---------|-------------|
| `setup` | First-time setup (clone repos, configure, build, start) |
| `doctor`, `doc` | Check de prerequisitos y entorno |

### Día a día

| Command | Shortcut | Descripción |
|---------|----------|-------------|
| `env [staging\|production]` | `e` | Switch de entorno |
| `logs [service] [-t N]` | `l` | Follow logs o tail última N líneas |
| `prettylogs [service]` | `pl` | Pretty-printed pino JSON logs |
| `reload [service]` | `r` | Recreate containers (force-recreate) |
| `restart [service]` | | Restart sin rebuild |
| `rebuild [service]` | `b` | Rebuild images y restart |
| `fresh [service]` | `bf` | Rebuild con `--no-cache` |
| `status` | `s`, `ps` | Status y puertos |
| `up [args]` | | Start services |
| `down [args]` | | Stop y remove containers |
| `stop [service]` | | Stop sin remover |
| `flush` | `clean` | (stub) Flush Redis + DBs — implementar cuando entren backends |
| `test` | | Health checks |
| `webhook` | `wh` | (stub) ngrok tunnel — no aplica todavía |

### Ejemplos

```bash
# Rebuild un servicio después de cambios
./cleom.sh rebuild cleom-ui-landing

# Follow logs
./cleom.sh logs cleom-ui-landing

# Tail últimas 50 líneas
./cleom.sh logs cleom-ui-landing -t 50

# Full clean rebuild (sin cache Docker)
./cleom.sh fresh cleom-ui-landing

# Stop everything
./cleom.sh down
```

## Workflow de desarrollo

Hot-reload activo por default — Next.js usa `npm run dev` con volume mounts (`docker-compose.local.yml`). La mayoría de los cambios se levantan sin rebuild.

Después de cambios mayores (deps nuevas, etc.):

```bash
./cleom.sh rebuild cleom-ui-landing
./cleom.sh logs cleom-ui-landing
./cleom.sh test
```

## Env files

Todas las llaves están documentadas en `.env.example`.

### Cómo funciona

1. Ponés `.env.staging` o `.env.production` en este directorio (del team lead) — o usás el bootstrap automático desde `.env.example` si todavía no hay secretos compartidos
2. `./cleom.sh env staging` lo copia a `.env` y corre `generate-envs.py`
3. `generate-envs.py` lee el `.env.example` de cada servicio y produce `envs/<service>.env` con:
   - URLs Docker-internas (`http://cleom-api:8001` en vez de `localhost`)
   - Mapeos de nombres de vars (cuando un servicio espera otro nombre)
   - Mismos nombres que en deploys cloud — sin remapeo manual

## Cómo sumar un servicio nuevo

Ver `CLAUDE.md` para el checklist completo. TL;DR — tocar 5 archivos:

1. `dockerfiles/cleom-<nuevo>.Dockerfile`
2. `docker-compose.yml` (+ `docker-compose.local.yml` si necesita hot-reload)
3. `cleom.sh` → `SERVICES`
4. `scripts/clone-repos.sh` y `scripts/doctor.sh` → `REPOS`
5. `generate-envs.py` → `SERVICES` dict

## Secretos

- Los `.env.*` se comparten por DM del team lead — **nunca committearlos**
- `.env.example` (committeado) documenta todas las llaves con placeholders
- El pre-commit hook bloquea commits con patrones de API keys
- Correr `./cleom.sh doctor` para verificar el entorno

## Notas

`cleom-setup`:
- Org GitHub: `cleomhq-cmd`
- Variable de entorno marcador: `CLEOM_ENV`
- `webhook` y `flush` son stubs hasta que existan backends que los necesiten
- `test` chequea `GET /` (200) en la landing — se extiende cuando entren backends con `/health`
