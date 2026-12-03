#!/bin/sh
# Points .deps/arcane_jaspr at a local arcane_jaspr checkout (default: the
# sibling ArcaneArts checkout), then checks that it is at the commit CI builds
# against (ARCANE_JASPR_REF in the Hosting workflow). CI clones that commit
# there instead.
#
#   tool/link_arcane_jaspr.sh [checkout]   link, then check
#   tool/link_arcane_jaspr.sh --check      check the current link only
#
# Exits 1 when the checkout is not at ARCANE_JASPR_REF or has uncommitted
# changes: the editor may not build against it.
set -eu
cd "$(dirname "$0")/.."
workflow=../.github/workflows/animus-web-firebase-hosting.yml
pinned=$(sed -n 's/^[[:space:]]*ARCANE_JASPR_REF:[[:space:]]*\([0-9a-f]\{40\}\).*/\1/p' "$workflow")
if [ -z "$pinned" ]; then
  echo "No ARCANE_JASPR_REF in $workflow" >&2
  exit 1
fi

check() {
  dir=.deps/arcane_jaspr
  if [ ! -f "$dir/pubspec.yaml" ]; then
    echo "No arcane_jaspr at $dir. Run tool/link_arcane_jaspr.sh <checkout>." >&2
    return 1
  fi
  head=$(git -C "$dir" rev-parse HEAD 2>/dev/null || echo "an unknown commit")
  if [ "$head" != "$pinned" ]; then
    echo "arcane_jaspr is at $head, not ARCANE_JASPR_REF $pinned." >&2
    echo "The editor may not build against it. Use a checkout of the pinned commit:" >&2
    echo "  git clone https://github.com/TimeZone-LLC/arcane_jaspr.git <dir>" >&2
    echo "  git -C <dir> checkout $pinned" >&2
    echo "  tool/link_arcane_jaspr.sh <dir>" >&2
    return 1
  fi
  if [ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]; then
    echo "arcane_jaspr is at ARCANE_JASPR_REF $pinned but has uncommitted changes." >&2
    return 1
  fi
  echo "arcane_jaspr is at ARCANE_JASPR_REF $pinned."
}

if [ "${1:-}" = "--check" ]; then
  check
  exit $?
fi

target="${1:-$HOME/Developer/RemoteGit/ArcaneArts/arcane_jaspr}"
if [ ! -f "$target/pubspec.yaml" ]; then
  echo "No arcane_jaspr checkout at $target" >&2
  exit 1
fi
mkdir -p .deps
rm -f .deps/arcane_jaspr
ln -s "$target" .deps/arcane_jaspr
echo ".deps/arcane_jaspr -> $target"
check
