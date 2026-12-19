#!/usr/bin/env bash
# Print `key=<cache key>` for the MatBox dependency cache: the commit each
# requirement line resolves to right now (git ls-remote), so the cache holds
# exactly what a fresh download would fetch, and a moved branch is a new key.
# Usage: matbox_requirements_key.sh PREFIX REQUIREMENTS_FILE...
set -euo pipefail
prefix="$1"; shift
lines=$(cat "$@" | tr -d '\r' | sed -e 's/#.*//' -e 's/[[:space:]]//g' | grep -v '^$' | sort -u)
resolved=""
for line in $lines; do
  url="${line%@*}"; ref="HEAD"
  if [[ "$line" == *@* && "${line##*@}" != *"/"* ]]; then ref="${line##*@}"; fi
  [[ "$line" != *@* ]] && url="$line"
  # never fails the step: a requirement that cannot be resolved (a network
  # timeout) gets a key no run reuses, below
  sha=$( (timeout 60 git ls-remote "$url" "$ref" "refs/heads/$ref" "refs/tags/$ref" "refs/tags/$ref^{}" 2>/dev/null || true) | awk 'NR==1{print $1}')
  if [ -z "$sha" ]; then
    # a requirement that cannot be resolved gets a key no run will reuse
    sha="unresolved-${GITHUB_RUN_ID:-local}-${RANDOM}"
  fi
  echo "dependency $line -> $sha" >&2
  resolved="$resolved $line=$sha"
done
echo "key=${prefix}-${RUNNER_OS:-local}-$(echo "$resolved" | sha256sum | cut -c1-16)"
