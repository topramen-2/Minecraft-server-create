#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
owner=$(gh api user --jq .login)
repo=${ALASKA_RELEASE_REPO:-$owner/atm10-alaska-client}
tag=${ALASKA_RELEASE_TAG:-atm10-8.6-alaska-1}
if ! gh repo view "$repo" --json visibility >/dev/null 2>&1; then
    gh repo create "$repo" --private --add-readme
fi
if [[ $(gh repo view "$repo" --json visibility --jq .visibility) != PRIVATE ]]; then
    echo "The household release includes third-party JARs. Choose a private release repository." >&2
    exit 1
fi
output=$(mktemp -d)
trap 'rm -rf -- "$output"' EXIT
python3 "$here/build.py" --repo "$repo" --tag "$tag" --out "$output/release" "$@"
gh release create "$tag" --repo "$repo" --draft --title "Alaska ATM10 8.6 for Windows" \
    --notes "Minecraft 1.21.1 / NeoForge 21.1.266 / Java 21 x64 (exact build in versions.json). Extract Windows-Setup.zip and double-click Install.cmd. Sign in to GitHub if prompted. You can also place the client ZIP parts beside Install.cmd." \
    "$output"/release/*
gh release edit "$tag" --repo "$repo" --draft=false
gh release view "$tag" --repo "$repo" --json url --jq .url
