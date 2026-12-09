#!/usr/bin/env bash
#
# Rebuilds a throwaway integration branch: the base branch plus every open pull request
# against it carrying the integration label, merged in PR-number order. Conflicting PRs are skipped.
# PRs from forks are never merged, so their code never runs with a write token.
#
# Run it inside a clone of the target repository (needs git, jq and an authenticated gh).
# Usage: integration-branch.sh [--push]
# Without --push the result is left as a detached HEAD for local inspection.
#
# Environment: INTEGRATION_BASE (main), INTEGRATION_LABEL (integration),
# INTEGRATION_BRANCH (integration), INTEGRATION_REMOTE (origin).
#
set -euo pipefail

base_branch=${INTEGRATION_BASE:-main}
label=${INTEGRATION_LABEL:-integration}
branch=${INTEGRATION_BRANCH:-integration}
remote=${INTEGRATION_REMOTE:-origin}
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}
output=${GITHUB_OUTPUT:-/dev/null}
push=false
if [[ ${1:-} == --push ]]; then
    push=true
fi

git fetch --quiet "$remote" "$base_branch"
# FETCH_HEAD, not $remote/$base_branch: single-branch clones of another branch have no such ref.
git checkout --quiet --detach FETCH_HEAD
base=$(git rev-parse HEAD)

# All open PRs against the base branch, paginated, then filtered by label here:
# `gh pr list --label` queries the search index, which lags behind label events.
# A head repository that is gone (deleted fork) counts as a fork.
prs=$(
    gh api --paginate "repos/{owner}/{repo}/pulls?state=open&base=$base_branch&per_page=100" |
        jq -rs --arg label "$label" '
            add // []
            | map(select(any(.labels[]; .name == $label)))
            | sort_by(.number)[]
            | [.number, (.head.repo.full_name != .base.repo.full_name), .title]
            | @tsv'
)

merged=()
skipped=()
while IFS=$'\t' read -r number fork title; do
    if [[ -z $number ]]; then
        continue
    fi
    if [[ $fork == true ]]; then
        skipped+=("#$number $title: from a fork, not merged")
        continue
    fi
    git fetch --quiet "$remote" "refs/pull/$number/head"
    head=$(git rev-parse FETCH_HEAD)
    if git merge --quiet --no-ff -m "$branch: #$number $title" "$head" >/dev/null 2>&1; then
        merged+=("#$number $title (\`${head:0:7}\`)")
    else
        conflicts=$(git diff --name-only --diff-filter=U | paste -sd, - | sed 's/,/, /g')
        git merge --abort
        skipped+=("#$number $title (\`${head:0:7}\`): conflicts in ${conflicts:-unknown files}")
    fi
done <<<"$prs"

result=$(git rev-parse HEAD)
pushed=false
if [[ $push == true ]]; then
    old=$(git ls-remote "$remote" "refs/heads/$branch" | cut -f1)
    if [[ -n $old ]] && git fetch --quiet "$remote" "$old" && [[ $(git rev-parse "$old^{tree}") == $(git rev-parse "HEAD^{tree}") ]]; then
        echo "Content of $branch is unchanged, not pushing."
    else
        git push --quiet --force-with-lease="refs/heads/$branch:$old" "$remote" "HEAD:refs/heads/$branch"
        pushed=true
    fi
fi

{
    echo "## \`$branch\` @ \`${result:0:7}\`"
    echo
    echo "Base: $base_branch @ \`${base:0:7}\`, pushed: $pushed"
    echo
    echo "### Merged"
    if ((${#merged[@]})); then printf -- '- %s\n' "${merged[@]}"; else echo "- none"; fi
    echo
    echo "### Skipped"
    if ((${#skipped[@]})); then printf -- '- %s\n' "${skipped[@]}"; else echo "- none"; fi
} >>"$summary"

{
    echo "sha=$result"
    echo "pushed=$pushed"
} >>"$output"
