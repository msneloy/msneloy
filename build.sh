#!/usr/bin/env bash
# Stable build entry point for the hosting providers.
#
# Cloudflare and Vercel both run `bash build.sh`, and that command never
# changes when the site's technology does: whatever the current stack needs
# to produce dist/ goes in here.
#
# The site is a Lean 4 program (see Main.lean). This installs the Lean
# toolchain manager, elan, when the machine has none; Lake then downloads the
# exact Lean version pinned in lean-toolchain on first use. `lake exe site`
# fetches the WakaTime snapshot and writes dist/. Pass --offline to build from
# the cached snapshot without touching the network.
set -euo pipefail
cd "$(dirname "$0")"

export PATH="$HOME/.elan/bin:$PATH"
if ! command -v lake >/dev/null 2>&1; then
  echo "Installing elan (the Lean toolchain manager)…"
  curl -sSfL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh \
    | sh -s -- -y --no-modify-path --default-toolchain none
fi

lake build
SITE_BUILD_DATE="$(date -u +%F)" lake exe site "$@"
