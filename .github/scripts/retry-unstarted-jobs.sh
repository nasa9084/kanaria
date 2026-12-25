#!/bin/bash
# Rerun the jobs of a workflow run that never started because GitHub had no Mac for them.
# GitHub cancels such a job by itself, with no steps and the annotation "The job was not acquired by Runner".
# Jobs that ran and failed are not a reason to rerun (but if both kinds are in the run, GitHub reruns both)
#
# Environment: GH_TOKEN, REPO (owner/name), RUN_ID
set -euo pipefail

: "${REPO:?}" "${RUN_ID:?}"
MAX_ATTEMPTS="${MAX_ATTEMPTS:-5}"

summary() {
  echo "$1"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >> "$GITHUB_STEP_SUMMARY"; fi
}

run=$(gh api "repos/$REPO/actions/runs/$RUN_ID")
attempt=$(jq -r .run_attempt <<<"$run")

# The jobs of the latest attempt
candidates=$(gh api "repos/$REPO/actions/runs/$RUN_ID/jobs?per_page=100" \
  | jq -r '.jobs[] | select(.conclusion == "cancelled" and (.steps | length) == 0) | [.id, .name] | @tsv')
unstarted=()
while IFS=$'\t' read -r id name; do
  [ -n "$id" ] || continue
  # A job cancelled by a newer push also has no steps, so look at the reason
  if gh api "repos/$REPO/check-runs/$id/annotations" | jq -e 'any(.[]; .message | contains("not acquired by Runner"))' >/dev/null; then
    unstarted+=("$name")
  fi
done <<<"$candidates"
if [ ${#unstarted[@]} -eq 0 ]; then
  summary "ランナーが割り当てられなかったジョブはない"
  exit 0
fi
summary "ランナーが割り当てられなかったジョブ（${attempt} 回目）: $(printf '%s、' "${unstarted[@]}" | sed 's/、$//')"

if [ "$attempt" -ge "$MAX_ATTEMPTS" ]; then
  summary "${MAX_ATTEMPTS} 回動かしたので、もう動かし直さない"
  exit 0
fi

# Rerunning an old run would cancel the newer one of the same branch (they share a concurrency group)
latest=$(jq -r '[.workflow_id, .event, (.head_branch | @uri)] | @tsv' <<<"$run" | {
  IFS=$'\t' read -r workflow event branch
  gh api "repos/$REPO/actions/workflows/$workflow/runs?event=$event&branch=$branch&per_page=1" | jq -r '.workflow_runs[0].id'
})
if [ "$latest" != "$RUN_ID" ]; then
  summary "同じブランチに新しい実行（$latest）があるので、動かし直さない"
  exit 0
fi

gh api -X POST "repos/$REPO/actions/runs/$RUN_ID/rerun-failed-jobs" >/dev/null
summary "動かし直した（$((attempt + 1)) 回目）"
