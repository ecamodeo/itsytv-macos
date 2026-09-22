#!/bin/bash
set -e

# Builds a signed (and notarized) installer package for Jamf distribution from
# the app produced by build-release.sh.
#
# Expected order of operations:
#   1. ./scripts/build-release.sh          builds + Developer ID signs the .app
#   2. notarize and staple the .app        (see build-release.sh output)
#   3. ./scripts/build-pkg.sh              wraps it in a signed .pkg
#
# The app must be stapled BEFORE packaging: the notarization ticket is stored
# inside the .app bundle, so packaging first would ship an unstapled app.

# Configuration
APP_NAME="Classroom Remote"
PKG_IDENTIFIER="com.pastapeddler.itsytv"
INSTALLER_IDENTITY="Developer ID Installer: Eric Amodeo (6AL72H622G)"
NOTARY_PROFILE="canisius"

# Paths
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

cd "$PROJECT_DIR"

VERSION=$(grep 'MARKETING_VERSION:' project.yml | grep -v CFBundle | sed 's/.*: *"\(.*\)"/\1/')
PKG_PATH="$DIST_DIR/ClassroomRemote-$VERSION.pkg"

SKIP_NOTARIZE=0
for arg in "$@"; do
    case "$arg" in
        --skip-notarize) SKIP_NOTARIZE=1 ;;
        *) echo "Unknown option: $arg"; echo "Usage: $0 [--skip-notarize]"; exit 1 ;;
    esac
done

echo "==> Version: $VERSION"

# --- Preflight -------------------------------------------------------------

if [ ! -d "$APP_BUNDLE" ]; then
    echo "ERROR: $APP_BUNDLE not found."
    echo "Run ./scripts/build-release.sh first."
    exit 1
fi

if ! security find-identity -v | grep -q "$INSTALLER_IDENTITY"; then
    echo "ERROR: installer certificate not found in the keychain:"
    echo "    $INSTALLER_IDENTITY"
    echo
    echo "This is a 'Developer ID Installer' certificate, which is separate from"
    echo "the 'Developer ID Application' certificate used to sign the app."
    echo "Create one at https://developer.apple.com/account/resources/certificates"
    exit 1
fi

echo "==> Verifying app signature..."
codesign --verify --deep --strict --verbose=1 "$APP_BUNDLE"

echo "==> Checking notarization ticket..."
if ! xcrun stapler validate "$APP_BUNDLE" >/dev/null 2>&1; then
    echo "ERROR: $APP_NAME.app has no stapled notarization ticket."
    echo "Notarize and staple the app before packaging:"
    echo "    xcrun notarytool submit \"$DIST_DIR/$APP_NAME-$VERSION.dmg\" --keychain-profile $NOTARY_PROFILE --wait"
    echo "    xcrun stapler staple \"$APP_BUNDLE\""
    exit 1
fi
echo "    ticket present"

# --- Build -----------------------------------------------------------------

echo "==> Building package..."
rm -f "$PKG_PATH"
pkgbuild \
    --component "$APP_BUNDLE" \
    --install-location /Applications \
    --identifier "$PKG_IDENTIFIER" \
    --version "$VERSION" \
    --sign "$INSTALLER_IDENTITY" \
    "$PKG_PATH"

# --- Notarize --------------------------------------------------------------

if [ "$SKIP_NOTARIZE" -eq 1 ]; then
    echo "==> Skipping notarization (--skip-notarize)"
else
    echo "==> Notarizing package (this can take a few minutes)..."
    xcrun notarytool submit "$PKG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait

    echo "==> Stapling ticket to package..."
    xcrun stapler staple "$PKG_PATH"
fi

# --- Verify ----------------------------------------------------------------

echo "==> Verifying package signature..."
pkgutil --check-signature "$PKG_PATH"

SHA256=$(shasum -a 256 "$PKG_PATH" | cut -d' ' -f1)

echo ""
echo "==> Package complete!"
echo "    PKG: $PKG_PATH"
echo "    SHA256: $SHA256"
echo ""
echo "Upload this .pkg to Jamf Pro (Settings > Computer Management > Packages),"
echo "then scope a policy to deploy it to teacher Macs."
echo ""
