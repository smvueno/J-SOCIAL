#!/usr/bin/env bash
# Copy the current commit to the public repository as one new commit, without history.
# Usage: JSOCIAL_PUBLIC_REMOTE=<git url> ./scripts/publish-public.sh <version>
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?usage: publish-public.sh <version, e.g. 1.0.0>}"
remote="${JSOCIAL_PUBLIC_REMOTE:?set JSOCIAL_PUBLIC_REMOTE to the public repository URL}"

if [ -n "$(git status --porcelain)" ]; then
  echo "Working tree is not clean. Commit first." >&2
  exit 1
fi

# Optional local guard: .release-denylist holds one pattern per line (names, paths,
# addresses) that must never appear in a public release. The file is not tracked.
if [ -f .release-denylist ]; then
  if git grep -I -i -n -E -f .release-denylist HEAD -- . >&2; then
    echo "Release stopped: the lines above match .release-denylist." >&2
    exit 1
  fi
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git clone --quiet "$remote" "$work/public" 2>/dev/null || git init --quiet "$work/public"
cd "$work/public"
git remote get-url origin >/dev/null 2>&1 || git remote add origin "$remote"
git checkout --quiet -B master
git rm -r --quiet --ignore-unmatch . >/dev/null
cd - >/dev/null
git archive HEAD | tar -x -C "$work/public"
cd "$work/public"
git add -A
if git rev-parse -q --verify "refs/tags/v${version}" >/dev/null; then
  git commit --quiet -m "Update v${version}"
  git push --quiet origin master
else
  git commit --quiet -m "Release v${version}"
  git tag "v${version}"
  git push --quiet origin master "v${version}"
fi
echo "Published v${version} to ${remote}"
