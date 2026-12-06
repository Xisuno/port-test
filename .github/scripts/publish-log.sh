#!/usr/bin/env bash
# Usage: publish-log.sh <name> <logfile> <status>
# Pushes the log to branch ci-logs so it can be read without the Actions log storage.
set -u
name="$1"; file="$2"; status="${3:-unknown}"
url="https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
work="$(mktemp -d)"
for attempt in 1 2 3 4 5; do
  rm -rf "$work/r"
  if ! git clone -q --depth 1 --branch ci-logs "$url" "$work/r" 2>/dev/null; then
    mkdir -p "$work/r"
    git -C "$work/r" init -q -b ci-logs
    git -C "$work/r" remote add origin "$url"
  fi
  if [ -f "$file" ]; then tail -c 5000000 "$file" > "$work/r/$name.log"; else echo "(log file $file missing)" > "$work/r/$name.log"; fi
  printf 'sha=%s\nrun=%s\nstatus=%s\n' "$GITHUB_SHA" "$GITHUB_RUN_ID" "$status" > "$work/r/$name.meta"
  git -C "$work/r" config user.name ci-logs
  git -C "$work/r" config user.email ci-logs@users.noreply.github.com
  git -C "$work/r" add -A
  git -C "$work/r" commit -q -m "log $name for ${GITHUB_SHA:0:7}" || true
  if git -C "$work/r" push -q origin ci-logs 2>/dev/null; then echo "published $name"; exit 0; fi
  sleep $((attempt * 3))
done
echo "could not publish $name" >&2
exit 1
