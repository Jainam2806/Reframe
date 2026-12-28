#!/usr/bin/env bash
# Starts a run again when its only trouble is that GitHub had no free Mac. A test that began is never repeated.
#
# Usage: restart-without-mac.sh <owner/repo> <run id>
set -euo pipefail

repository=$1
run=$2

jobs=$(gh api "repos/$repository/actions/runs/$run/jobs?per_page=100" \
    --jq '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") | "\(.id) \(.conclusion)"')
[ -n "$jobs" ] || { echo "Nothing went wrong."; exit 0; }

while read -r job conclusion; do
    # GitHub writes this down for a job that never got a machine.
    lost=$(gh api "repos/$repository/check-runs/$job/annotations" \
        --jq '[.[] | select(.message | startswith("The job was not acquired by Runner"))] | length')
    if [ "$conclusion" != cancelled ] || [ "$lost" = 0 ]; then
        echo "Job $job really ran or was stopped, so somebody has to look."
        exit 0
    fi
done <<< "$jobs"

if [ "${DRY_RUN:-}" = yes ]; then echo "Would start again."; exit 0; fi
gh api -X POST "repos/$repository/actions/runs/$run/rerun-failed-jobs" > /dev/null
echo "Started again."
