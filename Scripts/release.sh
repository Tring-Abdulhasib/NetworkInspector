#!/bin/zsh
# Cuts a release: bumps the version, builds the DMG, tags, pushes, and publishes a GitHub release
# with the DMG attached. Local development does not use this; run from Xcode (Debug, ⌘R) instead.
#
# Usage: Scripts/release.sh <version> [--draft]      e.g. Scripts/release.sh 0.4.0
#
# Release notes come from the "## <version>" section of RELEASE_NOTES.md, so write that first.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"; DRAFT=""
[[ "${2:-}" == "--draft" ]] && DRAFT="--draft"
[[ "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "Usage: $0 <x.y.z> [--draft]"; exit 1; }
TAG="v$VERSION"

command -v gh >/dev/null || { echo "Install the GitHub CLI: brew install gh"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Run: gh auth login"; exit 1; }

[[ "$(git branch --show-current)" == "main" ]] || { echo "Release from main."; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Working tree not clean; commit or stash first."; exit 1; }
git fetch -q origin main --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "main differs from origin/main; pull/push first."; exit 1; }
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && { echo "Tag $TAG already exists."; exit 1; }

NOTES=$(mktemp); trap 'rm -f "$NOTES"' EXIT
awk -v v="$VERSION" '
  /^## / { if (on) exit; if (index($0, "## " v) == 1) { on = 1; next } }
  on { print }' RELEASE_NOTES.md > "$NOTES"
[[ -s "$NOTES" ]] || { echo "No '## $VERSION' section in RELEASE_NOTES.md; add it first."; exit 1; }

# Bump the version in the project (build number = commit count) and commit it.
BUILD=$(git rev-list --count HEAD)
sed -i '' -E "s/MARKETING_VERSION = [0-9.]+;/MARKETING_VERSION = $VERSION;/; s/CURRENT_PROJECT_VERSION = [0-9]+;/CURRENT_PROJECT_VERSION = $BUILD;/" \
    NetworkInspector.xcodeproj/project.pbxproj
if [[ -n "$(git status --porcelain)" ]]; then
  git commit -qam "Release $VERSION"
fi

Scripts/build-dmg.sh
DMG="build/Pigeon-$VERSION.dmg"
[[ -f "$DMG" ]] || { echo "Missing $DMG"; exit 1; }
shasum -a 256 "$DMG" | awk '{print $1}' > "$DMG.sha256"

git tag -a "$TAG" -m "Pigeon $VERSION"
git push origin main "$TAG"

URL=$(gh release create "$TAG" "$DMG" "$DMG.sha256" --title "Pigeon $VERSION" --notes-file "$NOTES" --verify-tag $DRAFT)
echo "Released: $URL"
