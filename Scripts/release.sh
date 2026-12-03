#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ClipFlow — Release Automation Script (Universal Binary + Ad-Hoc + Ed25519)
# =============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="ClipFlow"
BUNDLE_ID="dev.alexmatos.clipflow"
GITHUB_REPO="${GITHUB_REPO:-Alexgmatosc/ClipFlow}"

UNSIGNED_DEV=false
POSITIONAL=()
for arg in "$@"; do
  case "$arg" in
    --unsigned-dev)
      UNSIGNED_DEV=true
      ;;
    *)
      POSITIONAL+=("$arg")
      ;;
  esac
done

VERSION="${POSITIONAL[0]:-0.8.1}"
BUILD_NUMBER="${POSITIONAL[1]:-$(git -C "${ROOT_DIR}" rev-list --count HEAD 2>/dev/null || echo 1)}"

DIST_DIR="${ROOT_DIR}/dist"
BUILD_DIR="${ROOT_DIR}/build/release"
APP_PATH="${DIST_DIR}/ClipFlow.app"
ZIP_PATH="${DIST_DIR}/ClipFlow.zip"
SIG_PATH="${ZIP_PATH}.sig"
SHA_PATH="${ZIP_PATH}.sha256"
DMG_PATH="${DIST_DIR}/ClipFlow.dmg"
DMG_SHA_PATH="${DMG_PATH}.sha256"
CASK_DIR="${DIST_DIR}/Casks"
CASK_PATH="${CASK_DIR}/clipflow.rb"
SIGN_TOOL="${ROOT_DIR}/Scripts/sign_release.swift"
DEFAULT_KEY_FILE="${HOME}/.config/clipflow/ed25519.key"

cd "${ROOT_DIR}"

if [[ "${UNSIGNED_DEV}" == "false" ]]; then
  if [[ -z "${CLIPFLOW_ED25519_PRIVATE_KEY:-}" && ! -f "${DEFAULT_KEY_FILE}" ]]; then
    echo "Error: Ed25519 private key not found (set CLIPFLOW_ED25519_PRIVATE_KEY or run Scripts/sign_release.swift keygen)." >&2
    echo "       Pass --unsigned-dev only for local unsigned development builds." >&2
    exit 1
  fi
fi

echo "==> [1/9] Running full test suite..."
xcodebuild test \
  -scheme "${SCHEME}" \
  -destination 'platform=macOS' \
  -quiet

echo "==> [2/9] Building Universal Release binary (arm64 + x86_64) v${VERSION} (${BUILD_NUMBER})..."
rm -rf "${DIST_DIR}" "${BUILD_DIR}"
mkdir -p "${DIST_DIR}" "${CASK_DIR}"

xcodebuild build \
  -scheme "${SCHEME}" \
  -configuration Release \
  -derivedDataPath "${BUILD_DIR}" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  MARKETING_VERSION="${VERSION}" \
  CURRENT_PROJECT_VERSION="${BUILD_NUMBER}" \
  -quiet

BUILT_APP="${BUILD_DIR}/Build/Products/Release/ClipFlow.app"
if [[ ! -d "${BUILT_APP}" ]]; then
  echo "Error: Built app not found at ${BUILT_APP}" >&2
  exit 1
fi

cp -R "${BUILT_APP}" "${APP_PATH}"
rm -rf "${BUILD_DIR}"

echo "==> [3/9] Signing ClipFlow.app (ad-hoc)..."
codesign --force --deep --sign - "${APP_PATH}"

echo "==> [4/9] Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

echo "==> [5/9] Packaging ClipFlow.zip and calculating SHA-256..."
ditto -c -k --sequesterRsrc --keepParent "${APP_PATH}" "${ZIP_PATH}"
SHA256="$(shasum -a 256 "${ZIP_PATH}" | awk '{print $1}')"
echo "${SHA256}  ClipFlow.zip" > "${SHA_PATH}"
echo "    SHA-256: ${SHA256}"

echo "==> [6/9] Packaging ClipFlow.dmg and calculating SHA-256..."
DMG_STAGE="$(mktemp -d)"
cp -R "${APP_PATH}" "${DMG_STAGE}/ClipFlow.app"
ln -s /Applications "${DMG_STAGE}/Applications"
hdiutil create \
  -volname "ClipFlow ${VERSION}" \
  -srcfolder "${DMG_STAGE}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}"
rm -rf "${DMG_STAGE}"
DMG_SHA256="$(shasum -a 256 "${DMG_PATH}" | awk '{print $1}')"
echo "${DMG_SHA256}  ClipFlow.dmg" > "${DMG_SHA_PATH}"
echo "    DMG SHA-256: ${DMG_SHA256}"

echo "==> [7/9] Signing release archive with Ed25519..."
if [[ "${UNSIGNED_DEV}" == "false" ]]; then
  "${SIGN_TOOL}" sign "${ZIP_PATH}"
  PUB_KEY="$(grep -E 'updateSigningPublicKeyBase64\s*=' "${ROOT_DIR}/ClipFlow/App/AppConstants.swift" | sed -E 's/.*"([^"]+)".*/\1/')"
  if [[ -z "${PUB_KEY}" ]]; then
    echo "Error: updateSigningPublicKeyBase64 is empty in AppConstants.swift" >&2
    exit 1
  fi
  "${SIGN_TOOL}" verify "${ZIP_PATH}" "${SIG_PATH}" "${PUB_KEY}"
else
  echo "    [WARN] Skipping Ed25519 signature (--unsigned-dev)"
fi

echo "==> [8/9] Generating Homebrew Cask at ${CASK_PATH}..."
cat > "${CASK_PATH}" <<EOF
cask "clipflow" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/${GITHUB_REPO}/releases/download/v#{version}/ClipFlow.zip"
  name "ClipFlow"
  desc "Native macOS clipboard history manager"
  homepage "https://github.com/${GITHUB_REPO}"

  depends_on macos: :sonoma

  app "ClipFlow.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/ClipFlow.app"],
                   sudo: false
    system_command "/usr/bin/tccutil",
                   args: ["reset", "Accessibility", "${BUNDLE_ID}"],
                   sudo: false,
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Application Support/ClipFlow",
    "~/Library/Preferences/${BUNDLE_ID}.plist",
  ]
end
EOF

echo "==> [9/9] Validating generated Cask and script syntax..."
ruby -c "${CASK_PATH}"
bash -n "${ROOT_DIR}/Scripts/release.sh"
bash -n "${ROOT_DIR}/Scripts/install.sh"

echo ""
echo "Release v${VERSION} (${BUILD_NUMBER}) ready:"
echo "  - App:          ${APP_PATH}"
echo "  - Zip:          ${ZIP_PATH}"
echo "  - Zip Checksum: ${SHA_PATH}"
echo "  - DMG:          ${DMG_PATH}"
echo "  - DMG Checksum: ${DMG_SHA_PATH}"
if [[ -f "${SIG_PATH}" ]]; then
  echo "  - Sig:          ${SIG_PATH}"
fi
echo "  - Cask:         ${CASK_PATH}"
