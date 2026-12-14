#!/usr/bin/env bash
# Writes the Sparkle update feed (appcast) for one release of the channel in CHANNEL. The feed holds
# only this release, which Sparkle offers to every older copy of the same channel.
#
#   CHANNEL=beta SPARKLE_PRIVATE_KEY=... ./scripts/make-appcast.sh <tag> <release notes> <output>
#
#   <tag>             the release's tag, such as v1.1.0 or v1.1.0-beta.1
#   <release notes>   a Markdown file with the release's notes, which Sparkle shows before updating
#   <output>          where to write the feed
#
# Run it after scripts/notarize.sh: it signs the zip with Sparkle's EdDSA key and reads the build
# number and minimum macOS version from the app it built. SPARKLE_PRIVATE_KEY is the base64 private
# key that `generate_keys -x` exports (see scripts/check-sparkle-key.sh).
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/channel.sh

fail() {
    echo "Error: $1" >&2
    exit 1
}

[ $# -eq 3 ] || fail "Usage: $0 <tag> <release notes> <output>"
tag="$1" notes_file="$2" output="$3"

[[ "$tag" =~ ^v[0-9]+(\.[0-9]+)*(-beta\.[1-9][0-9]*)?$ ]] || fail "'$tag' is not a version tag."
[ -f "$zip" ] || fail "$zip is missing. Run scripts/notarize.sh first."
[ -f "$notes_file" ] || fail "$notes_file is missing."
[ -n "${SPARKLE_PRIVATE_KEY:-}" ] || fail "SPARKLE_PRIVATE_KEY is not set."

sign_update=".build/artifacts/sparkle/Sparkle/bin/sign_update"
[ -x "$sign_update" ] || fail "$sign_update is missing. Run swift package resolve first."

plist_value() {
    plutil -extract "$1" raw -o - "$app/Contents/Info.plist"
}

repository="https://github.com/philfreshman/nightbar"
version="${tag#v}"
build_number="$(plist_value CFBundleVersion)"
minimum_macos="$(plist_value LSMinimumSystemVersion)"
download_url="$repository/releases/download/$tag/$(basename "$zip")"
release_page="$repository/releases/tag/$tag"
length="$(stat -f %z "$zip")"
pub_date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

# sign_update reads the key from standard input, so it stays out of the command line and the log.
signature="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign_update" -p --ed-key-file - "$zip")"

# The notes go in a CDATA section, which ends at the first "]]>", so split any "]]>" in the notes
# across two sections.
notes="$(cat "$notes_file")"
notes="${notes//']]>'/']]]]><![CDATA[>'}"

# Everything else in the feed comes from the checked tag, the app's Info.plist and fixed names, so
# it needs no XML escaping.
cat >"$output" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>$app_name</title>
        <link>$feed_url</link>
        <item>
            <title>$app_name $version</title>
            <pubDate>$pub_date</pubDate>
            <sparkle:version>$build_number</sparkle:version>
            <sparkle:shortVersionString>$version</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$minimum_macos</sparkle:minimumSystemVersion>
            <sparkle:fullReleaseNotesLink>$release_page</sparkle:fullReleaseNotesLink>
            <description sparkle:format="markdown"><![CDATA[$notes]]></description>
            <enclosure url="$download_url" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
        </item>
    </channel>
</rss>
EOF

xmllint --noout "$output"
echo "Wrote $output for $app_name $version"
