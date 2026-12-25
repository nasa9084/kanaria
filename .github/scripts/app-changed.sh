#!/bin/bash
# Does this run need a Mac? Prints app=true or app=false (for $GITHUB_OUTPUT), with the files it went by on stderr.
# Only files known to have nothing to do with the app or its tests are left out, so a new kind of file counts as the app's
#
# Environment: EVENT (github.event_name); for a push also GH_TOKEN, REPO (owner/name) and BRANCH
set -euo pipefail

: "${EVENT:?}"
case "$EVENT" in
  # HEAD is the merge of the PR into its base
  pull_request) base=$(git rev-parse HEAD^1) ;;
  push)
    # Everything since the last push that passed: a newer push cancels the run of the one before, which may have changed the app
    base=$(gh api "repos/$REPO/actions/workflows/test.yml/runs?event=push&branch=$BRANCH&status=success&per_page=1" --jq '.workflow_runs[0].head_sha // empty' || true)
    if [ -z "$base" ] || ! git fetch --quiet --depth=1 origin "$base"; then
      echo "比べる先がないので、すべて動かす" >&2
      echo "app=true"
      exit 0
    fi
    ;;
  *) echo "app=true"; exit 0 ;;
esac

# mozc/ and zenz/ are built by their own workflows; the app takes the release named in mozc/RELEASE.
# Mac/ has its own workflow too (mac.yml). CHANGELOG.md is shown in the app
unrelated='^(docs|website|design|tools|Mac|mozc|zenz|\.claude|Tests/Linux)/|^[^/]+\.md$|^LICENSE$|^\.github/workflows/|^\.github/scripts/(app-changed|check-conversion-imports|retry-unstarted-jobs|take-screenshots)\.sh$'
related='^(CHANGELOG\.md|mozc/RELEASE|\.github/workflows/test\.yml)$'

changed=$(git diff --name-only --no-renames "$base" HEAD)
app=$(grep -E "$related" <<<"$changed" || true; grep -vE "$unrelated" <<<"$changed" | grep . || true)
if [ -n "$app" ]; then
  echo "アプリかテストに関わる変更:" >&2
  sort -u <<<"$app" >&2
  echo "app=true"
else
  echo "アプリとテストに関わる変更がないので、Macを使わない" >&2
  echo "app=false"
fi
