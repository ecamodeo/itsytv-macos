#!/bin/bash
set -e

# Configuration
APP_NAME="Classroom Remote"
BUNDLE_ID="com.pastapeddler.itsytv"
VERSION=$(grep 'MARKETING_VERSION:' project.yml | grep -v CFBundle | sed 's/.*: *"\(.*\)"/\1/')
SIGNING_IDENTITY="Developer ID Application: Eric Amodeo (6AL72H622G)"

# Paths
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
DIST_DIR="$PROJECT_DIR/dist"
ARCHIVE_PATH="$DIST_DIR/ClassroomRemote.xcarchive"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"

cd "$PROJECT_DIR"
mkdir -p "$DIST_DIR"

echo "==> Version: $VERSION"

# Generate Xcode project from project.yml
echo "==> Generating Xcode project..."
xcodegen generate

# Archive without signing (avoids profile conflicts with dependencies)
echo "==> Archiving..."
xcodebuild -scheme itsytv -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$ARCHIVE_PATH" \
    archive \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    -quiet

ARCHIVE_APP="$ARCHIVE_PATH/Products/Applications/$APP_NAME.app"

echo "==> Checking architectures..."
lipo -info "$ARCHIVE_APP/Contents/MacOS/$APP_NAME"

# Find Developer ID provisioning profile
# A Developer ID provisioning profile is only required for capabilities this
# app does not use (iCloud, push, app groups). It is embedded when present and
# skipped otherwise; the entitlements below are injected either way.
PROFILE_DIR="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
PROFILE_PATH=""
if [ -d "$PROFILE_DIR" ]; then
    PROFILE_PATH=$(find "$PROFILE_DIR" -name "*.provisionprofile" -exec sh -c 'security cms -D -i "$1" 2>/dev/null | grep -q "Classroom Remote Developer ID" && echo "$1"' _ {} \; | head -1)
fi

if [ -n "$PROFILE_PATH" ]; then
    echo "==> Embedding provisioning profile: $PROFILE_PATH"
    cp "$PROFILE_PATH" "$ARCHIVE_APP/Contents/embedded.provisionprofile"
else
    echo "==> No 'Classroom Remote Developer ID' profile found - signing without one"
fi

# Sign frameworks and dylibs first
echo "==> Signing with Developer ID..."
find "$ARCHIVE_APP" \( -name "*.framework" -o -name "*.dylib" \) | while read -r item; do
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$item"
done

# Create resolved entitlements (Xcode variables aren't available during manual signing)
# Also inject application-identifier, team-identifier, and keychain-access-groups
# which Xcode adds automatically but manual codesign does not.
RESOLVED_ENTITLEMENTS="$DIST_DIR/classroom-remote-resolved.entitlements"
cp "$PROJECT_DIR/itsytv/itsytv-direct.entitlements" "$RESOLVED_ENTITLEMENTS"

# Inject entitlements that Xcode normally adds during signing
sed -i '' 's|</dict>|    <key>com.apple.application-identifier</key>\
    <string>6AL72H622G.com.pastapeddler.itsytv</string>\
    <key>com.apple.developer.team-identifier</key>\
    <string>6AL72H622G</string>\
    <key>keychain-access-groups</key>\
    <array>\
        <string>6AL72H622G.*</string>\
    </array>\
</dict>|' "$RESOLVED_ENTITLEMENTS"

# Sign the app bundle with resolved entitlements
codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" \
    --entitlements "$RESOLVED_ENTITLEMENTS" \
    "$ARCHIVE_APP"
rm "$RESOLVED_ENTITLEMENTS"

# Extract signed app
echo "==> Extracting app bundle..."
rm -rf "$APP_BUNDLE"
cp -R "$ARCHIVE_APP" "$APP_BUNDLE"
rm -rf "$ARCHIVE_PATH"

echo "==> Verifying signature..."
codesign --verify --deep --strict --verbose=1 "$APP_BUNDLE"

# Create DMG
echo "==> Creating DMG..."
rm -f "$DMG_PATH"
DMG_STAGING="$DIST_DIR/dmg-staging"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG_PATH"
rm -rf "$DMG_STAGING"

echo "==> Signing DMG..."
codesign --force --sign "$SIGNING_IDENTITY" "$DMG_PATH"

SHA256=$(shasum -a 256 "$DMG_PATH" | cut -d' ' -f1)

echo ""
echo "==> Build complete!"
echo "    App: $APP_BUNDLE"
echo "    DMG: $DMG_PATH"
echo "    SHA256: $SHA256"
echo ""
echo "Next steps for Jamf deployment:"
echo ""
echo "  1. Notarize the app (staple the .app, not the DMG -- the .pkg ships the app):"
echo "       xcrun notarytool submit \"$DMG_PATH\" --keychain-profile canisius --wait"
echo "       xcrun stapler staple \"$APP_BUNDLE\""
echo ""
echo "  2. Build the signed installer package for Jamf upload:"
echo "       ./scripts/build-pkg.sh"
echo ""
