#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ClipFlow — Universal macOS Installer (No Homebrew or Xcode required)
# =============================================================================

GITHUB_REPO="Alexgmatosc/ClipFlow"
BUNDLE_ID="dev.alexmatos.clipflow"
APP_NAME="ClipFlow.app"
INSTALL_DIR="/Applications"
if [[ -n "${CLIPFLOW_TAG:-}" ]]; then
  RELEASE_BASE_URL="https://github.com/${GITHUB_REPO}/releases/download/${CLIPFLOW_TAG}"
else
  RELEASE_BASE_URL="https://github.com/${GITHUB_REPO}/releases/latest/download"
fi
DOWNLOAD_URL="${RELEASE_BASE_URL}/ClipFlow.zip"
CHECKSUM_URL="${RELEASE_BASE_URL}/ClipFlow.zip.sha256"
SIGNATURE_URL="${RELEASE_BASE_URL}/ClipFlow.zip.sig"
ED25519_PUBLIC_KEY_B64="6KOFUY5sZHh3CVixHa5sH0u30kMxqX0ea5ErH49Vvu8="
ED25519_PUBLIC_KEY_SPKI_B64="MCowBQYDK2VwAyEA6KOFUY5sZHh3CVixHa5sH0u30kMxqX0ea5ErH49Vvu8="

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

verify_ed25519_signature() {
  local zip_path="$1"
  local sig_path="$2"

  # 1. Prefer CryptoKit via Swift when Xcode / Command Line Tools are installed
  if xcode-select -p >/dev/null 2>&1 && command -v swift >/dev/null 2>&1; then
    echo "==> Verificando firma criptográfica Ed25519 (CryptoKit)..."
    if ! swift - "${zip_path}" "${sig_path}" "${ED25519_PUBLIC_KEY_B64}" <<'SWIFT'
import CryptoKit
import Foundation

guard CommandLine.arguments.count == 4 else { exit(2) }
let zipURL = URL(fileURLWithPath: CommandLine.arguments[1])
let sigURL = URL(fileURLWithPath: CommandLine.arguments[2])
let pubB64 = CommandLine.arguments[3].trimmingCharacters(in: .whitespacesAndNewlines)

guard let pubData = Data(base64Encoded: pubB64),
      let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData),
      let archiveData = try? Data(contentsOf: zipURL),
      let sigText = try? String(contentsOf: sigURL, encoding: .utf8),
      let sigData = Data(base64Encoded: sigText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
    exit(1)
}

let digest = Data(SHA256.hash(data: archiveData))
exit(publicKey.isValidSignature(sigData, for: digest) ? 0 : 1)
SWIFT
    then
      echo "Error: La firma criptográfica Ed25519 de ClipFlow.zip no es válida. Instalación abortada." >&2
      exit 1
    fi
    return 0
  fi

  # 2. Fallback: OpenSSL 3 (e.g. Homebrew openssl@3) if available
  local openssl_bin=""
  for candidate in "$(command -v openssl || true)" "/opt/homebrew/opt/openssl@3/bin/openssl" "/usr/local/opt/openssl@3/bin/openssl"; do
    if [[ -n "${candidate}" && -x "${candidate}" ]]; then
      if "${candidate}" version 2>/dev/null | grep -q "^OpenSSL 3"; then
        openssl_bin="${candidate}"
        break
      fi
    fi
  done

  if [[ -n "${openssl_bin}" ]]; then
    echo "==> Verificando firma criptográfica Ed25519 (OpenSSL 3)..."
    cat > "${TMP_DIR}/pub.pem" <<EOF
-----BEGIN PUBLIC KEY-----
${ED25519_PUBLIC_KEY_SPKI_B64}
-----END PUBLIC KEY-----
EOF
    shasum -a 256 "${zip_path}" | awk '{print $1}' | xxd -r -p > "${TMP_DIR}/digest.bin"
    tr -d '\r\n ' < "${sig_path}" | base64 -d > "${TMP_DIR}/sig.bin"
    if ! "${openssl_bin}" pkeyutl -verify -pubin -inkey "${TMP_DIR}/pub.pem" -rawin -in "${TMP_DIR}/digest.bin" -sigfile "${TMP_DIR}/sig.bin" >/dev/null 2>&1; then
      echo "Error: La firma criptográfica Ed25519 de ClipFlow.zip no es válida. Instalación abortada." >&2
      exit 1
    fi
    return 0
  fi

  if [[ "${CLIPFLOW_REQUIRE_ED25519:-0}" == "1" ]]; then
    echo "Error: No se encontró Swift (Command Line Tools) ni OpenSSL 3 para verificar la firma Ed25519." >&2
    exit 1
  fi

  echo "Aviso: Swift (CLT) y OpenSSL 3 no están instalados; se omitió la verificación Ed25519 (SHA-256 verificado correctamente)." >&2
}

echo "==> Descargando la última versión de ClipFlow, checksum SHA-256 y firma Ed25519..."
curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/ClipFlow.zip"
curl -fsSL "${CHECKSUM_URL}" -o "${TMP_DIR}/ClipFlow.zip.sha256"
curl -fsSL "${SIGNATURE_URL}" -o "${TMP_DIR}/ClipFlow.zip.sig"

echo "==> Verificando integridad SHA-256..."
if ! (cd "${TMP_DIR}" && shasum -a 256 -c ClipFlow.zip.sha256); then
  echo "Error: La verificación SHA-256 de ClipFlow.zip falló. Instalación abortada." >&2
  exit 1
fi

verify_ed25519_signature "${TMP_DIR}/ClipFlow.zip" "${TMP_DIR}/ClipFlow.zip.sig"

echo "==> Cerrando instancia previa de ClipFlow (si existe)..."
pkill -x ClipFlow || true

echo "==> Descomprimiendo e instalando en ${INSTALL_DIR}/${APP_NAME}..."
ditto -x -k "${TMP_DIR}/ClipFlow.zip" "${TMP_DIR}/extracted"

if [[ ! -d "${TMP_DIR}/extracted/${APP_NAME}" ]]; then
  echo "Error: No se encontró ${APP_NAME} dentro del paquete descargado." >&2
  exit 1
fi

TARGET_APP="${INSTALL_DIR}/${APP_NAME}"
BACKUP_APP="${TARGET_APP}.backup"
rm -rf "${BACKUP_APP}"
if [[ -e "${TARGET_APP}" ]]; then
  mv "${TARGET_APP}" "${BACKUP_APP}"
fi

if ! mv "${TMP_DIR}/extracted/${APP_NAME}" "${TARGET_APP}"; then
  echo "Error: No se pudo instalar ${APP_NAME} en ${INSTALL_DIR}. Restaurando versión anterior..." >&2
  if [[ -e "${BACKUP_APP}" ]]; then
    mv "${BACKUP_APP}" "${TARGET_APP}" || true
  fi
  exit 1
fi
rm -rf "${BACKUP_APP}"

echo "==> Eliminando atributo de cuarentena de macOS..."
xattr -dr com.apple.quarantine "${TARGET_APP}"

echo "==> Restableciendo permiso de Accesibilidad previo (para actualizaciones limpias)..."
tccutil reset Accessibility "${BUNDLE_ID}" || true

echo "==> Abriendo ClipFlow y Ajustes de Accesibilidad..."
open "${TARGET_APP}"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

echo ""
echo "ClipFlow se ha instalado correctamente en ${TARGET_APP}."
echo "Solo debes activar el interruptor junto a «ClipFlow» en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad para habilitar el pegado automático con ⌘V."
