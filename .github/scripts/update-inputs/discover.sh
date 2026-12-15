#!/usr/bin/env bash
# Builds the matrix for update-inputs.yml.
#   discover.sh branches  records every update/inputs-* branch: its open PR,
#                         its head, and why the workflow may not replace it
#                         (empty when it may)
#   discover.sh matrix    combines that with `.#updateGroups`
# Env: GH_TOKEN, GH_REPO, BASE_SHA, EVENT, ONLY, RUNNER_TEMP, GITHUB_OUTPUT.
# Which App made a commit is only known to publish.sh, which checks it again.
set -euo pipefail

prefix=update/inputs-
branches_json="$RUNNER_TEMP/branches.json"

# Made through the API by an App: a bot authored it, and GitHub committed
# and signed it as web-flow. An amend changes the committer; an edit in the
# web UI changes the author.
by_bot() {
  [ "$(gh api "repos/$GH_REPO/commits/$1" \
    --jq '.author.type == "Bot" and .committer.login == "web-flow" and .commit.verification.verified')" = true ]
}

branches() {
  local prs ref head branch group pr base status ahead why
  prs="$(gh pr list --state open --limit 100 --json number,headRefName,baseRefName,isCrossRepository |
    jq --arg prefix "$prefix" '[.[] | select((.isCrossRepository | not) and (.headRefName | startswith($prefix)))]')"

  gh api "repos/$GH_REPO/git/matching-refs/heads/$prefix" --jq '.[] | "\(.ref) \(.object.sha)"' |
    while read -r ref head; do
      branch="${ref#refs/heads/}"
      group="${branch#"$prefix"}"
      read -r pr base < <(jq -r --arg b "$branch" \
        'first(.[] | select(.headRefName == $b) | "\(.number) \(.baseRefName)") // ""' <<< "$prs")
      why=""
      if [ -n "$pr" ]; then
        if [ "$base" != main ]; then
          why="$branch: PR #$pr targets $base, not main; leaving it alone"
        elif [ "$(gh api "repos/$GH_REPO/pulls/$pr" --jq .commits)" != 1 ] || ! by_bot "$head"; then
          why="$branch has commits not made by the workflow; leaving PR #$pr alone"
        fi
      else
        # Without a PR, the branch must be merged, or one bot commit on main.
        read -r status ahead < <(gh api "repos/$GH_REPO/compare/$BASE_SHA...$head" --jq '"\(.status) \(.ahead_by)"')
        if [ "$status" != identical ] && [ "$status" != behind ] && { [ "$ahead" != 1 ] || ! by_bot "$head"; }; then
          why="$branch has unmerged commits not made by the workflow; delete the branch to resume updates"
        fi
      fi
      jq -n --arg group "$group" --arg pr "$pr" --arg head "$head" --arg why "$why" \
        '{group: $group, pr: $pr, head: $head, why: $why}'
    done | jq -s . > "$branches_json"

  cat "$branches_json"
  echo "refresh=$(jq 'any(.[]; .pr != "" and .why == "")' "$branches_json")" >> "$GITHUB_OUTPUT"
}

matrix() {
  local groups matrix
  if [ "$EVENT" = push ] && [ "$(jq 'any(.[]; .pr != "" and .why == "")' "$branches_json")" != true ]; then
    echo 'matrix=[]' >> "$GITHUB_OUTPUT"
    return
  fi

  groups="$(nix eval --json .#updateGroups)"
  if [ -n "$ONLY" ] && ! jq -e --arg g "$ONLY" 'has($g)' <<< "$groups" > /dev/null; then
    echo "::error::No update group named $ONLY"
    exit 1
  fi

  jq -r --slurpfile b "$branches_json" \
    'keys[] as $g | $b[0][] | select(.group == $g and .why != "") | "::notice::\(.why)"' <<< "$groups"

  matrix="$(jq -c --slurpfile b "$branches_json" --arg event "$EVENT" --arg only "$ONLY" '
    to_entries
    | map(.key as $g
          | (first($b[0][] | select(.group == $g)) // {pr: "", head: "", why: ""}) as $branch
          | {group: $g, inputs: (.value | join(" ")), pr: $branch.pr, head: $branch.head, why: $branch.why})
    | map(select(($only == "" or .group == $only) and .why == ""))
    | if $event == "push" then map(select(.pr != "")) else . end
    | map(del(.why))
  ' <<< "$groups")"
  echo "matrix=$matrix" >> "$GITHUB_OUTPUT"
  echo "Groups to update: $matrix"
}

"$@"
