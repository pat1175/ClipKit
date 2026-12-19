#!/bin/bash
# Publishes a GitHub release that ClipKit's in-app updater picks up.
# Usage: scripts/release.sh 1.1.0
#
# Signs with the Developer ID certificate of TEAM_ID. Notarizes when the notarytool keychain profile
# NOTARY_PROFILE exists (create it once with:
#   xcrun notarytool store-credentials ClipKit --apple-id <apple-id> --team-id <team-id>).
set -euo pipefail

VERSION="${1:?usage: scripts/release.sh <version>}"
TEAM_ID="${TEAM_ID:-9WDAPQ72UZ}"
NOTARY_PROFILE="${NOTARY_PROFILE:-ClipKit}"
PROJECT=ClipKit.xcodeproj/project.pbxproj

cd "$(dirname "$0")/.."
[[ -z "$(git status --porcelain)" ]] || { echo "error: working tree is not clean" >&2; exit 1; }
git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null && { echo "error: tag v$VERSION exists" >&2; exit 1; }

BUILD=$(( $(sed -n 's/.*CURRENT_PROJECT_VERSION = \([0-9]*\);/\1/p' "$PROJECT" | head -1) + 1 ))
sed -i '' \
    -e "s/MARKETING_VERSION = .*;/MARKETING_VERSION = $VERSION;/" \
    -e "s/CURRENT_PROJECT_VERSION = .*;/CURRENT_PROJECT_VERSION = $BUILD;/" \
    "$PROJECT"

OUT=$(mktemp -d)
COMMITTED=
# On failure, undo the version bump so the script can simply be rerun.
trap 'rm -rf "$OUT"; [[ -n "$COMMITTED" ]] || git checkout -- "$PROJECT"' EXIT
# No injected get-task-allow entitlement: notarization rejects it.
xcodebuild -quiet -project ClipKit.xcodeproj -scheme ClipKit -configuration Release SYMROOT="$OUT/build" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$TEAM_ID" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS=--timestamp build
APP="$OUT/build/Release/ClipKit.app"
codesign --verify --strict "$APP"

ZIP="$OUT/ClipKit.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    RESULT=$(xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)
    if [[ "$(jq -r .status <<<"$RESULT")" != "Accepted" ]]; then
        ID=$(jq -r .id <<<"$RESULT")
        echo "error: notarization failed ($(jq -r .status <<<"$RESULT"))" >&2
        xcrun notarytool log "$ID" --keychain-profile "$NOTARY_PROFILE" >&2
        exit 1
    fi
    xcrun stapler staple "$APP"
    rm "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
else
    echo "warning: notarytool profile '$NOTARY_PROFILE' not found: release is signed but not notarized" >&2
fi

git commit -qam "Release v$VERSION"
COMMITTED=1
git tag "v$VERSION"
git push origin HEAD "v$VERSION"
gh release create "v$VERSION" "$ZIP" --repo pat1175/ClipKit --title "ClipKit $VERSION" --generate-notes
