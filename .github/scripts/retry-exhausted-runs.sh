#!/bin/bash
# Rerun the workflow runs that retry-unstarted-jobs.sh gave up on after 5 attempts because GitHub had no Mac.
# Called once an hour, for the runs made within a day. The decision is that script's, with more attempts allowed
#
# Environment: GH_TOKEN, REPO (owner/name)
set -euo pipefail

: "${REPO:?}"
since=$(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%SZ)

runs=$(for status in failure cancelled; do
  gh api -X GET "repos/$REPO/actions/runs" -f status="$status" -f created=">=$since" -F per_page=100 \
    --jq '.workflow_runs[] | select(.run_attempt >= 5) | .id'
done | sort -u)
if [ -z "$runs" ]; then
  echo "5回とも始まらなかった実行はない"
  exit 0
fi

failed=0
for id in $runs; do
  echo "実行 $id"
  # GitHub allows a run to be rerun 50 times
  RUN_ID="$id" MAX_ATTEMPTS=50 "$(dirname "$0")/retry-unstarted-jobs.sh" || failed=1
done
exit "$failed"
