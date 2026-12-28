#!/usr/bin/env bash
# Finds the .ipa that the pull request of a commit on main built, and says where it is as "<artifact id> <run id>".
#
# Usage: find-app.sh <owner/repo> <commit>. Only for a commit that was-tested.sh said "yes" to, so the files are the same.
set -euo pipefail

repository=$1
commit=$2

head=$(gh api "repos/$repository/commits/$commit/pulls" --jq '[.[] | select(.merged_at != null)][0].head.sha // ""')
[ -n "$head" ] || { echo "No merged pull request holds $commit." >&2; exit 1; }

# The newest one, because a check can be started again.
app=$(gh api "repos/$repository/actions/runs?head_sha=$head&event=pull_request&per_page=100" --jq '.workflow_runs[].id' \
    | while read -r run; do
        gh api "repos/$repository/actions/runs/$run/artifacts?per_page=100" \
            --jq '.artifacts[] | select((.name | endswith(".ipa")) and (.expired | not)) | "\(.id) \(.workflow_run.id)"'
    done | sort -n | tail -1)
[ -n "$app" ] || { echo "The pull request of $commit has no .ipa, or GitHub no longer keeps it." >&2; exit 1; }
echo "$app"
