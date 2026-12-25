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

# Right after a run ends, GitHub sometimes answers 404 for a moment
read_api() {
  local answer
  for wait in 10 30 60 0; do
    if answer=$(gh api "$1"); then
      printf '%s\n' "$answer"
      return 0
    fi
    sleep "$wait"
  done
  return 1
}

run=$(read_api "repos/$REPO/actions/runs/$RUN_ID")
attempt=$(jq -r .run_attempt <<<"$run")

# The jobs of the latest attempt
candidates=$(read_api "repos/$REPO/actions/runs/$RUN_ID/jobs?per_page=100" \
  | jq -r '.jobs[] | select(.conclusion == "cancelled" and (.steps | length) == 0) | [.id, .name] | @tsv')
unstarted=()
while IFS=$'\t' read -r id name; do
  [ -n "$id" ] || continue
  # A job cancelled by a newer push also has no steps, so look at the reason
  if read_api "repos/$REPO/check-runs/$id/annotations" | jq -e 'any(.[]; .message | contains("not acquired by Runner"))' >/dev/null; then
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

# A pull request that was merged, closed or pushed to since does not need the result any more
if [ "$(jq -r .event <<<"$run")" = pull_request ]; then
  head=$(gh api "$(jq -r '"repos/" + (.head_repository.full_name // "gone/gone") + "/branches/" + (.head_branch | @uri)' <<<"$run")" --jq .commit.sha 2>/dev/null || true)
  if [ "$head" != "$(jq -r .head_sha <<<"$run")" ]; then
    summary "PRのブランチがもうないか、先に進んでいるので、動かし直さない"
    exit 0
  fi
fi

# Rerunning an old run would cancel the newer one of the same branch (they share a concurrency group), or send an older
# build to TestFlight after a newer one. The title tells the apps sent by the same workflow apart
latest=$(jq -r '[.workflow_id, .event, (.head_branch | @uri)] | @tsv' <<<"$run" | {
  IFS=$'\t' read -r workflow event branch
  read_api "repos/$REPO/actions/workflows/$workflow/runs?event=$event&branch=$branch&per_page=30"
} | jq -r --argjson run "$run" '[.workflow_runs[] | select(.event != "workflow_dispatch" or .display_title == $run.display_title)][0].id')
if [ "$latest" != "$RUN_ID" ]; then
  summary "同じブランチに新しい実行（$latest）があるので、動かし直さない"
  exit 0
fi

if ! gh api -X POST "repos/$REPO/actions/runs/$RUN_ID/rerun-failed-jobs" >/dev/null; then
  # Someone may have been faster
  [ "$(read_api "repos/$REPO/actions/runs/$RUN_ID" | jq -r .run_attempt)" -gt "$attempt" ] || exit 1
  summary "ほかで動かし直されていた"
  exit 0
fi
summary "動かし直した（$((attempt + 1)) 回目）"
