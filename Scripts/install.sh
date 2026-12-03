#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ClipFlow — Universal macOS Installer (No Homebrew or Xcode required)
# =============================================================================

GITHUB_REPO="Alexgmatosc/ClipFlow"
BUNDLE_ID="dev.alexmatos.clipflow"
APP_NAME="ClipFlow.app"
INSTALL_DIR="/Applications"
RELEASE_BASE_URL="https://github.com/${GITHUB_REPO}/releases/latest/download"
DOWNLOAD_URL="${RELEASE_BASE_URL}/ClipFlow.zip"
CHECKSUM_URL="${RELEASE_BASE_URL}/ClipFlow.zip.sha256"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "==> Descargando la última versión de ClipFlow y su checksum SHA-256..."
curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/ClipFlow.zip"
curl -fsSL "${CHECKSUM_URL}" -o "${TMP_DIR}/ClipFlow.zip.sha256"

echo "==> Verificando integridad SHA-256..."
if ! (cd "${TMP_DIR}" && shasum -a 256 -c ClipFlow.zip.sha256); then
  echo "Error: La verificación SHA-256 de ClipFlow.zip falló. Instalación abortada." >&2
  exit 1
fi

echo "==> Cerrando instancia previa de ClipFlow (si existe)..."
pkill -x ClipFlow || true

echo "==> Descomprimiendo e instalando en ${INSTALL_DIR}/${APP_NAME}..."
ditto -x -k "${TMP_DIR}/ClipFlow.zip" "${TMP_DIR}/extracted"

if [[ ! -d "${TMP_DIR}/extracted/${APP_NAME}" ]]; then
  echo "Error: No se encontró ${APP_NAME} dentro del paquete descargado." >&2
  exit 1
fi

rm -rf "${INSTALL_DIR}/${APP_NAME}"
mv "${TMP_DIR}/extracted/${APP_NAME}" "${INSTALL_DIR}/${APP_NAME}"

echo "==> Eliminando atributo de cuarentena de macOS..."
xattr -dr com.apple.quarantine "${INSTALL_DIR}/${APP_NAME}"

echo "==> Restableciendo permiso de Accesibilidad previo (para actualizaciones limpias)..."
tccutil reset Accessibility "${BUNDLE_ID}" || true

echo "==> Abriendo ClipFlow y Ajustes de Accesibilidad..."
open "${INSTALL_DIR}/${APP_NAME}"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

echo ""
echo "ClipFlow se ha instalado correctamente en ${INSTALL_DIR}/${APP_NAME}."
echo "Solo debes activar el interruptor junto a «ClipFlow» en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad para habilitar el pegado automático con ⌘V."
