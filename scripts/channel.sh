# shellcheck shell=bash disable=SC2034 # the scripts that source this file read its variables
# Names for the release channel in CHANNEL, shared by the build, notarize and appcast scripts.
# Source it from the repo root: `source scripts/channel.sh`. It sets:
#
#   app_name      the app's name, which is also the app bundle's name
#   app           the app bundle, build/<app_name>.app
#   zip, dmg      the release assets in build/
#   feed_file     the Sparkle feed's file name on GitHub Pages
#   feed_url      the Sparkle feed's address
#   bundle_id     the bundle identifier
#
# CHANNEL is "stable" (the default) or "beta". The beta is a separate app with its own name, bundle
# identifier and feed, so it can sit next to the stable app. Resources/Info.plist holds the stable
# app's values; scripts/build-app.sh writes the beta's over them.

# The stable names are fixed: the website's /download, install.sh and the updater in Nightbar 1.0
# download releases/latest/download/Nightbar.zip and Nightbar.dmg.
case "${CHANNEL:=stable}" in
    stable)
        app_name="Nightbar"
        asset_name="Nightbar"
        feed_file="appcast.xml"
        bundle_id="local.nightbar.Nightbar"
        ;;
    beta)
        app_name="Nightbar (beta)"
        asset_name="Nightbar-beta"
        feed_file="appcast-beta.xml"
        bundle_id="local.nightbar.Nightbar.beta"
        ;;
    *)
        echo "Error: CHANNEL is '$CHANNEL'; use stable or beta." >&2
        exit 1
        ;;
esac

app="build/$app_name.app"
zip="build/$asset_name.zip"
dmg="build/$asset_name.dmg"
feed_url="https://philfreshman.github.io/nightbar/$feed_file"
