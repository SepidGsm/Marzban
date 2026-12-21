#!/usr/bin/env bash
set -Eeuo pipefail

# Install the published XHTTP backport image into an official Marzban 0.8.4
# installation. Existing environment and data mounts are left intact.

APP_NAME="${APP_NAME:-marzban}"
APP_DIR="/opt/${APP_NAME}"
COMPOSE_FILE="${APP_DIR}/docker-compose.yml"
PATCHED_IMAGE="ghcr.io/sepidgsm/marzban-xhttp:0.8.4-xhttp.1"

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
info() { printf '\n==> %s\n' "$*"; }

usage() {
    cat <<EOF
Usage: sudo bash marzban-xhttp.sh install

Installs the published XHTTP backport image into the official Marzban 0.8.4
installation at ${APP_DIR}. It preserves .env, database and /var/lib/marzban.
Set APP_NAME if the official installer used a custom application name.
EOF
}

[[ "${1:-}" == "@" ]] && shift
case "${1:-}" in
    install|update) ;;
    -h|--help|help|'') usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

[[ "$(id -u)" == 0 ]] || die "Run this script as root (use sudo)."
[[ -f "$COMPOSE_FILE" && -f "${APP_DIR}/.env" ]] || die "Official Marzban installation not found under ${APP_DIR}. Install Marzban 0.8.4 first."
command -v docker >/dev/null 2>&1 || die "Docker is not installed."
docker compose version >/dev/null 2>&1 || die "Docker Compose plugin is required."

CURRENT_VERSION="$(docker compose -f "$COMPOSE_FILE" -p "$APP_NAME" exec -T marzban python -c 'import app; print(app.__version__)' 2>/dev/null)" || die "Could not read the running Marzban version. Start Marzban and retry."
[[ "$CURRENT_VERSION" == "0.8.4" ]] || die "This image targets Marzban 0.8.4; detected ${CURRENT_VERSION}. No files were changed."

WORK_DIR="$(mktemp -d)"
COMPOSE_BACKUP="${COMPOSE_FILE}.before-xhttp.$(date +%Y%m%d%H%M%S).bak"
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

info "Pulling published XHTTP image"
docker pull "$PATCHED_IMAGE"

info "Saving Compose backup and selecting the published image"
cp -p "$COMPOSE_FILE" "$COMPOSE_BACKUP"
awk -v image="$PATCHED_IMAGE" '
  /^services:[[:space:]]*$/ { in_services=1; print; next }
  in_services && /^  marzban:[[:space:]]*$/ { in_marzban=1; print; next }
  in_marzban && /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { in_marzban=0 }
  in_marzban && /^    image:[[:space:]]*/ { print "    image: " image; replaced=1; next }
  { print }
  END { if (!replaced) exit 42 }
' "$COMPOSE_FILE" > "${WORK_DIR}/docker-compose.yml" || die "Could not safely update Compose. Original file is unchanged."
install -m "$(stat -c '%a' "$COMPOSE_FILE")" "${WORK_DIR}/docker-compose.yml" "$COMPOSE_FILE"

if ! docker compose -f "$COMPOSE_FILE" -p "$APP_NAME" up -d --no-deps --force-recreate marzban; then
    cp -p "$COMPOSE_BACKUP" "$COMPOSE_FILE"
    docker compose -f "$COMPOSE_FILE" -p "$APP_NAME" up -d --no-deps marzban || true
    die "Deployment failed; Compose was restored from ${COMPOSE_BACKUP}."
fi

info "Backport installed"
printf 'Compose backup: %s\n' "$COMPOSE_BACKUP"
printf 'Published image: %s\n' "$PATCHED_IMAGE"
printf 'downloadSettings is configured per inbound in streamSettings.xhttpSettings.extra.\n'
