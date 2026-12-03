#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ClipFlow — Release Automation Script (Universal Binary + Ad-Hoc Signing)
# =============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="ClipFlow"
BUNDLE_ID="dev.alexmatos.clipflow"
VERSION="${1:-0.6.0}"
BUILD_NUMBER="${2:-$(git -C "${ROOT_DIR}" rev-list --count HEAD 2>/dev/null || echo 1)}"
GITHUB_REPO="${GITHUB_REPO:-Alexgmatosc/ClipFlow}"

DIST_DIR="${ROOT_DIR}/dist"
BUILD_DIR="${ROOT_DIR}/build/release"
APP_PATH="${DIST_DIR}/ClipFlow.app"
ZIP_PATH="${DIST_DIR}/ClipFlow.zip"
CASK_DIR="${DIST_DIR}/Casks"
CASK_PATH="${CASK_DIR}/clipflow.rb"

cd "${ROOT_DIR}"

echo "==> [1/7] Running full test suite..."
xcodebuild test \
  -scheme "${SCHEME}" \
  -destination 'platform=macOS' \
  -quiet

echo "==> [2/7] Building Universal Release binary (arm64 + x86_64)..."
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

echo "==> [3/7] Signing ClipFlow.app (ad-hoc)..."
codesign --force --deep --sign - "${APP_PATH}"

echo "==> [4/7] Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

echo "==> [5/7] Packaging ClipFlow.zip and calculating SHA-256..."
ditto -c -k --sequesterRsrc --keepParent "${APP_PATH}" "${ZIP_PATH}"
SHA256="$(shasum -a 256 "${ZIP_PATH}" | awk '{print $1}')"
echo "    SHA-256: ${SHA256}"

echo "==> [6/7] Generating Homebrew Cask at ${CASK_PATH}..."
cat > "${CASK_PATH}" <<EOF
cask "clipflow" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/${GITHUB_REPO}/releases/download/v#{version}/ClipFlow.zip"
  name "ClipFlow"
  desc "Gestor nativo de historial de portapapeles para macOS"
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

echo "==> [7/7] Validating generated Cask and script syntax..."
ruby -c "${CASK_PATH}"
bash -n "${ROOT_DIR}/Scripts/release.sh"

echo ""
echo "Release v${VERSION} ready:"
echo "  - App:  ${APP_PATH}"
echo "  - Zip:  ${ZIP_PATH}"
echo "  - Cask: ${CASK_PATH}"
