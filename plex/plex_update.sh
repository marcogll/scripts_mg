#!/bin/bash
# Actualizar Plex Media Server en Debian usando curl.

set -Eeuo pipefail

echo "=== Iniciando actualización de Plex Media Server ==="

if [[ "$EUID" -ne 0 ]]; then
    echo "Error: ejecuta este script como root."
    exit 1
fi

for command in curl dpkg dpkg-deb apt-get mktemp; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "Error: falta el comando requerido: $command"
        exit 1
    fi
done

ARCH="$(dpkg --print-architecture)"

if [[ "$ARCH" != "amd64" ]]; then
    echo "Error: esta descarga es para amd64; el sistema utiliza $ARCH."
    exit 1
fi

# Conserva el canal y la distribución del script original.
DOWNLOAD_URL="https://plex.tv/downloads/latest/5?channel=16&build=linux-x86_64&distro=debian"

# Token opcional: export PLEX_TOKEN='tu_token'
CURL_AUTH=()
if [[ -n "${PLEX_TOKEN:-}" ]]; then
    CURL_AUTH=(--header "X-Plex-Token: ${PLEX_TOKEN}")
fi

TEMP_DIR="$(mktemp -d)"
DEB_FILE="$TEMP_DIR/plexmediaserver_latest.deb"

trap 'rm -rf -- "$TEMP_DIR"' EXIT
trap 'echo "Error: actualización interrumpida en la línea $LINENO." >&2' ERR

echo "Descargando Plex..."

curl \
    --fail \
    --location \
    --show-error \
    --retry 3 \
    --connect-timeout 30 \
    "${CURL_AUTH[@]}" \
    --output "$DEB_FILE" \
    "$DOWNLOAD_URL"

echo "Validando el paquete..."

if ! dpkg-deb --info "$DEB_FILE" >/dev/null 2>&1; then
    echo "Error: el archivo descargado no es un paquete Debian válido."
    exit 1
fi

PACKAGE="$(dpkg-deb --field "$DEB_FILE" Package)"
VERSION="$(dpkg-deb --field "$DEB_FILE" Version)"
PACKAGE_ARCH="$(dpkg-deb --field "$DEB_FILE" Architecture)"

if [[ "$PACKAGE" != "plexmediaserver" || "$PACKAGE_ARCH" != "$ARCH" ]]; then
    echo "Error: paquete inesperado: $PACKAGE ($PACKAGE_ARCH)."
    exit 1
fi

echo "Versión descargada: $VERSION"
echo "Instalando Plex Media Server..."

if ! dpkg -i "$DEB_FILE"; then
    echo "Intentando resolver dependencias..."
    apt-get update
    apt-get --fix-broken install -y
fi

echo "Verificando la instalación..."

STATUS="$(dpkg-query -W -f='${Status}' plexmediaserver 2>/dev/null || true)"
INSTALLED_VERSION="$(dpkg-query -W -f='${Version}' plexmediaserver 2>/dev/null || true)"

if [[ "$STATUS" != "install ok installed" || "$INSTALLED_VERSION" != "$VERSION" ]]; then
    echo "Error: no se pudo confirmar la instalación de la versión $VERSION."
    exit 1
fi

echo "=== Actualización completada ==="
echo "Plex Media Server instalado: $INSTALLED_VERSION"
echo "Si se ejecuta en Docker, reinicia el contenedor desde TrueNAS SCALE."
echo "Los cambios dentro del contenedor pueden perderse al recrearlo."
