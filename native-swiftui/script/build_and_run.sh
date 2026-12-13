#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
# A release (dmg, notarize) is an optimized build with no library path baked
# in, so it opens ~/Pictures/iconzzz (or the folder chosen in Settings) on any
# Mac. Local builds point at the library next to this repo.
RELEASE=0
case "$MODE" in dmg|--dmg|notarize|--notarize) RELEASE=1 ;; esac
# Installed and released apps are optimized builds (about ten times faster at
# the colour analysis than a debug build); plain run and debug stay debug.
OPTIMIZED=$RELEASE
case "$MODE" in install|--install|bundle|--bundle) OPTIMIZED=1 ;; esac
APP_NAME="iconzzz"
BUNDLE_ID="com.akakika.iconzzz"
MIN_SYSTEM_VERSION="26.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIBRARY_ROOT="$(cd "$ROOT_DIR/.." && pwd)"

# Version: marketing version from version.env, build number = git commit count.
# shellcheck disable=SC1091
source "$ROOT_DIR/version.env"
BUILD_NUMBER="$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 1)"
GIT_COMMIT="$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)"
if [[ -n "$(git -C "$ROOT_DIR" status --porcelain -- . 2>/dev/null)" ]]; then
  GIT_COMMIT="$GIT_COMMIT+"   # uncommitted changes in the app
fi
BUILD_DATE="$(date +%Y-%m-%d)"

# Signing: the Developer ID identity on this Mac, so the signature (and any
# permission macOS ties to it) stays the same across rebuilds. Falls back to
# ad-hoc when there is none — e.g. after the certificate expires.
# Override with SIGN_IDENTITY=<sha1 or name>, or SIGN_IDENTITY=- for ad-hoc.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | awk -F'"' '/Developer ID Application/ {split($0, a, " "); print a[2]; exit}')"
  SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
NOTARY_PROFILE="${NOTARY_PROFILE:-kika-notary}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode-beta.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer
fi
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
APP_ICON_NAME="AppIcon"
# The app icon is one picture: Kika's own icon, made in iconzzz (13 Dec,
# "Black Glass Square 2"). It is used whole and as it is, only scaled to
# Apple's 824 body; every size comes from it. To change the icon, replace
# this one file.
APP_ICON_PICTURE="$ROOT_DIR/Resources/AppIcon.png"
# The accent colour (Linen & Ink's link blue-grey) goes into Assets.car,
# so switches, list selection and focus rings take it instead of the system blue.
APP_ASSETS="$ROOT_DIR/Resources/Assets.xcassets"

# Only the modes that launch the app quit the running one first. A release
# or a bundle for the test VM leaves the app on this Mac alone.
case "$MODE" in
  bundle|--bundle|dmg|--dmg|notarize|--notarize) ;;
  *)
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    pkill -x "GodIconNative" >/dev/null 2>&1 || true
    ;;
esac

cd "$ROOT_DIR"
if [[ "$OPTIMIZED" == 1 ]]; then
  swift build -c release
  BUILD_BINARY="$(swift build -c release --show-bin-path)/$APP_NAME"
else
  swift build
  BUILD_BINARY="$(swift build --show-bin-path)/$APP_NAME"
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

build_app_icon() {
  # Assets.car holds only the accent colour now; the icon is the .icns.
  xcrun actool "$APP_ASSETS" \
    --compile "$APP_RESOURCES" \
    --accent-color AccentColor \
    --platform macosx \
    --minimum-deployment-target "$MIN_SYSTEM_VERSION" \
    --output-partial-info-plist "$(mktemp -d)/assets-partial.plist" >/dev/null
  local iconset
  iconset="$(mktemp -d)/$APP_ICON_NAME.iconset"
  swift "$ROOT_DIR/script/make_app_icon.swift" --body "$APP_ICON_PICTURE" "$iconset" >/dev/null
  iconutil -c icns "$iconset" -o "$APP_RESOURCES/$APP_ICON_NAME.icns"
  [[ -f "$APP_RESOURCES/Assets.car" && -f "$APP_RESOURCES/$APP_ICON_NAME.icns" ]] || {
    echo "The app icon or the accent colour was not built" >&2
    exit 1
  }
}
build_app_icon

# What's new: one Markdown file per version, shown once after an update.
if [[ -d "$LIBRARY_ROOT/docs/release-notes" ]]; then
  cp -R "$LIBRARY_ROOT/docs/release-notes" "$APP_RESOURCES/release-notes"
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleIconFile</key>
  <string>$APP_ICON_NAME</string>
  <key>NSAccentColorName</key>
  <string>AccentColor</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleShortVersionString</key>
  <string>$MARKETING_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>IconzzzGitCommit</key>
  <string>$GIT_COMMIT</string>
  <key>IconzzzBuildDate</key>
  <string>$BUILD_DATE</string>
  <key>NSHumanReadableCopyright</key>
  <string>© 2026 AKAKIKA.COM</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

# Local builds find the library next to the repo; a release finds none.
if [[ "$RELEASE" == 0 ]]; then
  /usr/libexec/PlistBuddy -c "Add :LSEnvironment dict" \
    -c "Add :LSEnvironment:ICON_CROPPER_ROOT string $LIBRARY_ROOT" "$INFO_PLIST"
fi

sign_app() {
  local timestamp="--timestamp=none"
  [[ "${1:-}" == "release" ]] && timestamp="--timestamp"
  if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --sign - "$APP_BUNDLE" >/dev/null
    echo "Signed ad-hoc (no Developer ID identity found)"
  else
    # Hardened runtime: required for notarization, harmless for local use.
    codesign --force $timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
    echo "Signed with $(codesign -dvv "$APP_BUNDLE" 2>&1 | awk -F= '/^Authority/ {print $2; exit}')"
  fi
  codesign --verify --strict "$APP_BUNDLE"
}

notarize_app() {
  if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "Notarizing needs a Developer ID identity; none found." >&2
    exit 1
  fi
  if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    cat >&2 <<NOTE
No notarytool profile named "$NOTARY_PROFILE" in the keychain yet. Store one once
(it asks for an app-specific password from account.apple.com):

  xcrun notarytool store-credentials $NOTARY_PROFILE --apple-id <your Apple ID> --team-id <your team ID>

then run this again.
NOTE
    exit 1
  fi
  sign_app release
  local zip="$DIST_DIR/$APP_NAME-$MARKETING_VERSION.zip"
  /usr/bin/ditto -c -k --keepParent "$APP_BUNDLE" "$zip"
  xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP_BUNDLE"
  /usr/bin/ditto -c -k --keepParent "$APP_BUNDLE" "$zip"
  spctl --assess --type execute --verbose "$APP_BUNDLE"
  echo "Notarized: $zip"
}

open_app() {
  ICON_CROPPER_ROOT="$LIBRARY_ROOT" /usr/bin/open -n "$APP_BUNDLE"
}

install_app() {
  local dest="/Applications/$APP_NAME.app"
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  rm -rf "$dest"
  cp -R "$APP_BUNDLE" "$dest"
  # Refresh LaunchServices so the app shows up in Spotlight/Launchpad immediately.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$dest" >/dev/null 2>&1 || true
  echo "Installed to $dest"
  /usr/bin/open "$dest"
}

# Drag-to-Applications disk image with the app icon and a background that
# says what to do. Signed; notarized and stapled when a notarytool profile
# exists. Written to dist/iconzzz-<version>.dmg.
make_dmg() {
  local dmg="$DIST_DIR/$APP_NAME-$MARKETING_VERSION.dmg"
  local notarize=0
  if [[ "$SIGN_IDENTITY" != "-" ]] && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    notarize=1
  fi
  # The app inside is notarized and stapled first, so a copy dragged out of
  # the DMG opens without a network check, offline too.
  if [[ "$notarize" == 1 ]]; then
    local app_zip
    app_zip="$(mktemp -d)/$APP_NAME.zip"
    /usr/bin/ditto -c -k --keepParent "$APP_BUNDLE" "$app_zip"
    xcrun notarytool submit "$app_zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP_BUNDLE"
    xcrun stapler validate "$APP_BUNDLE"
  fi
  local stage
  stage="$(mktemp -d)"
  cp -R "$APP_BUNDLE" "$stage/"
  rm -f "$dmg"
  create-dmg \
    --volname "$APP_NAME $MARKETING_VERSION" \
    --volicon "$APP_RESOURCES/$APP_ICON_NAME.icns" \
    --background "$ROOT_DIR/Resources/dmg/background.tiff" \
    --window-pos 200 120 \
    --window-size 640 400 \
    --icon-size 112 \
    --text-size 13 \
    --icon "$APP_NAME.app" 170 190 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 470 190 \
    --no-internet-enable \
    "$dmg" "$stage" >/dev/null
  if [[ "$SIGN_IDENTITY" != "-" ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
  fi
  if [[ "$notarize" == 1 ]]; then
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
  else
    echo "Not notarized (no \"$NOTARY_PROFILE\" profile). Other Macs will ask before opening it."
  fi
  shasum -a 256 "$dmg"
  echo "DMG: $dmg"
}

if [[ "$MODE" == "dmg" || "$MODE" == "--dmg" ]]; then
  sign_app release
elif [[ "$MODE" != "--notarize" && "$MODE" != "notarize" ]]; then
  sign_app
fi

case "$MODE" in
  --notarize|notarize)
    notarize_app
    ;;
  --dmg|dmg)
    make_dmg
    ;;
  run)
    open_app
    ;;
  --bundle|bundle)
    echo "Built $APP_BUNDLE"
    ;;
  --install|install)
    install_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null && echo "Launched from /Applications"
    ;;
  --debug|debug)
    ICON_CROPPER_ROOT="$LIBRARY_ROOT" lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|install|bundle|dmg|notarize|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
