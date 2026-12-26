#!/usr/bin/env bash
# Verify Dart formatting for files changed in this change set.
#
# The repository predates the Dart 3.14 formatter (88+ legacy files), so CI
# gates formatting on changed files instead of forcing a whole-repo sweep.
# Override the comparison base with FORMAT_BASE=<git-ref>. Pass explicit file
# paths as arguments to check those files directly.
set -euo pipefail
cd "$(dirname "$0")/.."

files=()
if [ "$#" -gt 0 ]; then
  for f in "$@"; do
    [ -f "$f" ] && files+=("$f")
  done
else
  repo_root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
  base="${FORMAT_BASE:-}"
  if [ -n "$base" ] && ! git -C "$repo_root" rev-parse --verify "${base}^{commit}" >/dev/null 2>&1; then
    base=""
  fi
  if [ -z "$base" ]; then
    if [ -n "${CI:-}" ] && git -C "$repo_root" rev-parse --verify HEAD^ >/dev/null 2>&1; then
      base="HEAD^"
    else
      base="HEAD"
    fi
  fi
  if [ -z "$base" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && files+=("$f")
    done < <(find lib test -name '*.dart' | sort)
  else
    while IFS= read -r f; do
      f="${f#mobile/}"
      [ -n "$f" ] && [ -f "$f" ] && files+=("$f")
    done < <(git -C "$repo_root" diff --name-only --diff-filter=ACMR "$base" -- 'mobile/*.dart')
  fi
fi

if [ "${#files[@]}" -eq 0 ]; then
  echo "No changed Dart files; format check skipped."
  exit 0
fi

dart format --output=none --set-exit-if-changed "${files[@]}"
