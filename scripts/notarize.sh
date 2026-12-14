#!/usr/bin/env bash
# Notarizes the app for the channel in CHANNEL and packages it for a release:
#
#   stable (default)   build/Nightbar.zip, build/Nightbar.dmg
#   beta               build/Nightbar-beta.zip, build/Nightbar-beta.dmg
#
# The zip is for install.sh and Sparkle's updates, the disk image for the website's download button.
# scripts/channel.sh names the app and the files for each channel.
#
# Build the app first with SIGNING_IDENTITY set (see scripts/build-app.sh); the disk image is signed
# with the same identity. Apple's notary service needs credentials, from one of:
#
#   NOTARY_PROFILE                                     a keychain profile saved with
#                                                      `xcrun notarytool store-credentials`
#   NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID   an App Store Connect API key (used in CI)
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/channel.sh

fail() {
    echo "Error: $1" >&2
    exit 1
}

[ -d "$app" ] || fail "$app is missing. Run scripts/build-app.sh first."
[ -n "${SIGNING_IDENTITY:-}" ] || fail "Set SIGNING_IDENTITY to the Developer ID that signed $app."

if [ -n "${NOTARY_PROFILE:-}" ]; then
    credentials=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY_PATH:-}" ]; then
    credentials=(--key "$NOTARY_KEY_PATH" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER_ID:?}")
else
    fail "Set NOTARY_PROFILE, or NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER_ID."
fi

# Reads one field from notarytool's JSON answer; plutil reads JSON as well as property lists.
json_field() {
    plutil -extract "$1" raw -o - - <<<"$2" 2>/dev/null || true
}

# Sends a file to Apple's notary service and waits for the verdict. When Apple rejects it, prints
# Apple's log, which names each problem.
notarize() {
    local file="$1" answer id status
    echo "Notarizing $file (this usually takes a few minutes)"
    answer="$(xcrun notarytool submit "$file" "${credentials[@]}" --wait --output-format json)" || true
    id="$(json_field id "$answer")"
    status="$(json_field status "$answer")"
    if [ "$status" != "Accepted" ]; then
        echo "Apple did not notarize $file: ${status:-no answer}" >&2
        if [ -n "$id" ]; then
            xcrun notarytool log "$id" "${credentials[@]}" >&2 || true
        fi
        exit 1
    fi
}

zip_app() {
    rm -f "$zip"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
}

# The notary service takes a zip, not a bare app. Stapling then puts Apple's ticket inside the app,
# so Gatekeeper accepts it without asking Apple, even offline. Zip it again to ship the stapled app.
zip_app
notarize "$zip"
xcrun stapler staple "$app"
zip_app

# The disk image shows the app next to a link to Applications, so people drag it across.
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/$app_name.app"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -volname "$app_name" -srcfolder "$staging" -format UDZO "$dmg" >/dev/null
codesign --sign "$SIGNING_IDENTITY" --timestamp "$dmg"
notarize "$dmg"
xcrun stapler staple "$dmg"

# Ask Gatekeeper what it will say on someone else's Mac.
spctl --assess --type execute --verbose "$app"
spctl --assess --type open --context context:primary-signature --verbose "$dmg"

echo "Notarized $zip and $dmg"
