#!/usr/bin/env bash
# Builds the app bundle from the Swift package, with the Sparkle framework inside it.
#
#   ./scripts/build-app.sh                  build/Nightbar.app
#   CHANNEL=beta ./scripts/build-app.sh     build/Nightbar (beta).app
#
# scripts/channel.sh names the app for each channel, so other scripts find it by sourcing that file.
# Set SIGNING_IDENTITY to sign it with a Developer ID, as releases do (see scripts/notarize.sh).
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/channel.sh

fail() {
    echo "Error: $1" >&2
    exit 1
}

swift build -c release
binary_dir="$(swift build -c release --show-bin-path)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
binary="$app/Contents/MacOS/Nightbar"
cp "$binary_dir/Nightbar" "$binary"
cp Resources/Info.plist "$app/Contents/Info.plist"

# SwiftPM marks the binary as built with the SDK of its deployment target, so macOS would draw its
# controls the way older SDKs did. Mark it with the SDK it was built with, and keep the deployment
# target SwiftPM wrote from Package.swift. This turns on every behaviour macOS gates on the SDK,
# not only the controls, and only in this app bundle: `swift run` and `swift test` keep the old
# ones, so check SDK-dependent changes (such as the contrast layer) in the built app.
min_macos="$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" { print $2; exit }')"
[ -n "$min_macos" ] || fail "Could not read the deployment target of $binary."
xcrun vtool -set-build-version macos "$min_macos" "$(xcrun --show-sdk-version)" -replace \
    -output "$binary" "$binary"

# The beta is a separate app, so it gets its own name, bundle identifier and update feed.
if [ "$CHANNEL" = beta ]; then
    plist="$app/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string "$bundle_id" "$plist"
    plutil -replace CFBundleName -string "$app_name" "$plist"
    plutil -replace CFBundleDisplayName -string "$app_name" "$plist"
    plutil -replace SUFeedURL -string "$feed_url" "$plist"
fi

# SwiftPM puts Sparkle.framework next to the binary. ditto keeps the framework's symlinks.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
[ -d "$binary_dir/Sparkle.framework" ] || fail "Sparkle.framework is missing from $binary_dir."
ditto "$binary_dir/Sparkle.framework" "$sparkle"

# Sparkle's XPC services are only for sandboxed apps, and Nightbar is not sandboxed.
rm -rf "$sparkle/Versions/B/XPCServices" "$sparkle/XPCServices"

# The binary loads Sparkle through @rpath, so tell it to look in Contents/Frameworks. Package.swift
# stays free of unsafe linker flags, so the path is added here.
if ! otool -l "$binary" | grep -q '@executable_path/../Frameworks '; then
    install_name_tool -add_rpath @executable_path/../Frameworks "$binary"
fi

# Compile the Icon Composer icon into Assets.car (macOS 26+) and AppIcon.icns (older macOS).
mkdir -p "$app/Contents/Resources"
xcrun actool Resources/AppIcon.icon \
    --compile "$app/Contents/Resources" \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --app-icon AppIcon \
    --output-partial-info-plist build/AppIcon-partial.plist \
    > /dev/null

# Releases set SIGNING_IDENTITY to a Developer ID certificate. Apple notarizes only apps signed with
# the hardened runtime and a secure timestamp. Without it, an ad hoc signature is enough to run
# locally and to use "Launch at Login".
if [ -n "${SIGNING_IDENTITY:-}" ]; then
    sign_options=(--sign "$SIGNING_IDENTITY" --options runtime --timestamp)
else
    sign_options=(--sign -)
fi

# Sign from the inside out, in the order Sparkle's documentation gives: its helper tools, then the
# framework, then the app. --deep would sign them all the same way, which Sparkle warns against.
# codesign refuses files with Finder information, which iCloud Drive and other file providers add to
# bundles in folders they sync, such as Documents, and add again soon after it is removed, at times
# before codesign has read them. So each piece loses its extended attributes, which signing does not
# need, right before it is signed, and again for each of a few more tries.
for code in "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" "$sparkle" "$app"; do
    for attempt in 1 2 3 4 5; do
        xattr -cr "$code"
        codesign --force "${sign_options[@]}" "$code" && break
        [ "$attempt" -lt 5 ] || fail "Could not sign $code."
        echo "Signing $code again: something added extended attributes while it was signed."
    done
done

echo "Built $app"
