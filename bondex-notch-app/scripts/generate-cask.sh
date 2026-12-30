#!/bin/bash
#
# Renders the Homebrew Cask definition for Bondex Notch from a release version
# and DMG SHA-256 checksum.
#
# Usage:
#   ./scripts/generate-cask.sh <version> <sha256> [output-path]
#
# Without an output path, prints the cask to stdout.

set -euo pipefail

VERSION="${1:-}"
SHA256="${2:-}"
OUTPUT="${3:-}"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "give a semantic version like 1.2.1"
[[ "$SHA256" =~ ^[0-9a-fA-F]{64}$ ]] || fail "give a 64-character hex SHA-256 checksum"

SHA256="$(printf '%s' "$SHA256" | tr '[:upper:]' '[:lower:]')"

render() {
  cat <<EOF
cask "bondex-notch" do
  version "$VERSION"
  sha256 "$SHA256"

  url "https://github.com/RithyBondeth/Bondex-Notch/releases/download/v#{version}/Bondex.Notch.dmg"
  name "Bondex Notch"
  desc "Dynamic Island-style live notch surface for macOS"
  homepage "https://github.com/RithyBondeth/Bondex-Notch"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Bondex Notch.app"

  zap trash: [
    "~/.bondex-notch",
    "~/Library/Application Support/com.bondex.notch",
    "~/Library/Caches/com.bondex.notch",
    "~/Library/Preferences/com.bondex.notch.plist",
  ]
end
EOF
}

if [[ -n "$OUTPUT" ]]; then
  mkdir -p "$(dirname "$OUTPUT")"
  render > "$OUTPUT"
else
  render
fi
