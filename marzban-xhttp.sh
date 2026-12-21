#!/usr/bin/env bash
set -Eeuo pipefail

# One-command installer for the XHTTP downloadSettings backport.
# It layers the backport onto the image already configured by the official
# Marzban installer, so existing database and Xray data stay on their mounts.

REPO="SepidGsm/Marzban"
BRANCH="xhttp-download-settings-v0.8.4"
APP_NAME="${APP_NAME:-marzban}"
APP_DIR="/opt/${APP_NAME}"
COMPOSE_FILE="${APP_DIR}/docker-compose.yml"
PATCHED_IMAGE="local/marzban:xhttp-download-settings-v0.8.4"

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
info() { printf '\n==> %s\n' "$*"; }

usage() {
    cat <<EOF
Usage: sudo bash marzban-xhttp.sh install

Run the official Marzban installer first on a new server. This command then
adds the XHTTP downloadSettings backport to the Marzban installation at
${APP_DIR}, preserving its .env, database and /var/lib/marzban data.
Set APP_NAME if the official installer used a custom name.
EOF
}

[[ "${1:-}" == "@" ]] && shift
case "${1:-}" in
    install|update) ;;
    -h|--help|help|'') usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

[[ "$(id -u)" == 0 ]] || die "Run this script as root (use sudo)."
[[ -f "$COMPOSE_FILE" && -f "${APP_DIR}/.env" ]] || die "Official Marzban installation not found under ${APP_DIR}. Install Marzban with the official installer first."
command -v docker >/dev/null 2>&1 || die "Docker is not installed."
docker compose version >/dev/null 2>&1 || die "Docker Compose plugin is required."

# Read the image configured for the marzban service, without changing other
# services (for example a MariaDB container).
BASE_IMAGE="$(awk '
  /^services:[[:space:]]*$/ { in_services=1; next }
  in_services && /^  marzban:[[:space:]]*$/ { in_marzban=1; next }
  in_marzban && /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { in_marzban=0 }
  in_marzban && /^    image:[[:space:]]*/ { sub(/^    image:[[:space:]]*/, ""); gsub(/["\047]/, ""); print; exit }
' "$COMPOSE_FILE")"
[[ -n "$BASE_IMAGE" ]] || die "Could not find the marzban image in ${COMPOSE_FILE}."

WORK_DIR="$(mktemp -d)"
COMPOSE_BACKUP="${COMPOSE_FILE}.before-xhttp.$(date +%Y%m%d%H%M%S).bak"
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

info "Downloading backport source"
curl -fsSL "https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz" -o "${WORK_DIR}/source.tar.gz"
mkdir -p "${WORK_DIR}/source"
tar -xzf "${WORK_DIR}/source.tar.gz" -C "${WORK_DIR}/source" --strip-components=1

for f in app/subscription/v2ray.py app/xray/config.py app/xray/xhttp.py; do
    [[ -f "${WORK_DIR}/source/${f}" ]] || die "Backport source is missing ${f}."
done

info "Building a small overlay on ${BASE_IMAGE}"
docker image inspect "$BASE_IMAGE" >/dev/null 2>&1 || docker pull "$BASE_IMAGE"
docker tag "$BASE_IMAGE" local/marzban:xhttp-base
cat > "${WORK_DIR}/Dockerfile" <<'EOF'
FROM local/marzban:xhttp-base
COPY source/app/subscription/v2ray.py /code/app/subscription/v2ray.py
COPY source/app/xray/config.py /code/app/xray/config.py
COPY source/app/xray/xhttp.py /code/app/xray/xhttp.py
EOF
docker build --pull=false -t "$PATCHED_IMAGE" "$WORK_DIR"

info "Saving Compose backup and selecting the patched image"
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
printf 'Image: %s\n' "$PATCHED_IMAGE"
printf 'downloadSettings is enabled per inbound by adding it to streamSettings.xhttpSettings.extra.\n'
