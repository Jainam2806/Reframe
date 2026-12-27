#!/usr/bin/env bash
# Says "yes" when a commit on main holds exactly the files that already passed the iPhone tests in its pull request.
#
# Usage: was-tested.sh <owner/repo> <commit>. Anything that is not certain means "no", and then the tests run.
set -euo pipefail

repository=$1
commit=$2

tree() { gh api "repos/$repository/git/commits/$1" --jq .tree.sha; }

answer() {
    local head files
    head=$(gh api "repos/$repository/commits/$commit/pulls" --jq '[.[] | select(.merged_at != null)][0].head.sha // ""')
    [ -n "$head" ] || return 1
    files=$(tree "$commit") && [ -n "$files" ] && [ "$files" = "$(tree "$head")" ] || return 1
    # The newest run counts, because a check can be started again.
    [ "$(gh api "repos/$repository/commits/$head/check-runs?check_name=iPhone%20build%20and%20tests" \
        --jq '[.check_runs[] | select(.app.slug == "github-actions")] | max_by(.id).conclusion')" = success ]
}

if answer; then echo yes; else echo no; fi
