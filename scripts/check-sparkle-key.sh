#!/usr/bin/env bash
# Checks that the Sparkle signing key is ready for a release, before anything is built:
#
#   - SUPublicEDKey in Info.plist holds a real public key, not an empty value or a placeholder.
#   - SPARKLE_PRIVATE_KEY holds the private key that belongs to it.
#
# A wrong key would not stop the release, but every installed copy would refuse its update.
#
#   SPARKLE_PRIVATE_KEY=... ./scripts/check-sparkle-key.sh [Info.plist]
#
# SPARKLE_PRIVATE_KEY is the file `generate_keys -x` exports: the base64 of a 32-byte EdDSA key.
set -euo pipefail

cd "$(dirname "$0")/.."

plist="${1:-Resources/Info.plist}"

fail() {
    echo "Error: $1" >&2
    exit 1
}

public_key="$(plutil -extract SUPublicEDKey raw -o - "$plist" 2>/dev/null || true)"
# An EdDSA public key is 32 bytes, which base64 writes as 43 characters and one "=".
[[ "$public_key" =~ ^[A-Za-z0-9+/]{43}=$ ]] ||
    fail "SUPublicEDKey in $plist is '$public_key', not a Sparkle public key. Add the one generate_keys printed."
[ -n "${SPARKLE_PRIVATE_KEY:-}" ] || fail "SPARKLE_PRIVATE_KEY is not set."

# Work out the private key's public half with CryptoKit. The key stays in the environment, out of
# the command line and the log.
matching_key="$(
    swift - <<'EOF'
import CryptoKit
import Foundation

let secret = ProcessInfo.processInfo.environment["SPARKLE_PRIVATE_KEY", default: ""]
guard let seed = Data(base64Encoded: secret.trimmingCharacters(in: .whitespacesAndNewlines)),
    let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed)
else {
    exit(1)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
EOF
)" || fail "SPARKLE_PRIVATE_KEY is not a private key exported with generate_keys -x."

[ "$matching_key" = "$public_key" ] ||
    fail "SPARKLE_PRIVATE_KEY does not belong to SUPublicEDKey in $plist."

echo "The Sparkle signing key matches SUPublicEDKey in $plist."
