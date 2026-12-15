#!/usr/bin/env bash
# Publishes one group's update from update-inputs.yml: a commit that is
# BASE_SHA with only flake.lock replaced, then the branch and its PR.
# Env: GH_TOKEN and APP_SLUG (the App's), GH_REPO, BASE_SHA, GROUP,
# UPDATE_DIR, and from discover PR_NUMBER and BRANCH_HEAD (empty when there
# is none).
set -euo pipefail

branch="update/inputs-$GROUP"
title="chore(flake): Update $GROUP inputs"
app="${APP_SLUG}[bot]"
no_ref=0000000000000000000000000000000000000000
jq -e '.nodes.root' "$UPDATE_DIR/flake.lock" > /dev/null

# Prints "<author login> <committer login> <tree> <parents, comma-separated>".
describe() {
  gh api "repos/$GH_REPO/commits/$1" \
    --jq '"\(.author.login // "-") \(.committer.login // "-") \(.commit.tree.sha) \([.parents[].sha] | join(","))"'
}

# Discover only knows a bot made the head; replace it only if this App
# authored it through the API (committed as web-flow), or if the branch is
# already merged.
if [ -n "$BRANCH_HEAD" ]; then
  read -r author committer _ _ < <(describe "$BRANCH_HEAD")
  status="$(gh api "repos/$GH_REPO/compare/$BASE_SHA...$BRANCH_HEAD" --jq .status)"
  if { [ "$author" != "$app" ] || [ "$committer" != web-flow ]; } &&
    [ "$status" != identical ] && [ "$status" != behind ]; then
    echo "::warning::$branch head was authored by $author and committed by $committer, not by $app through the API; leaving it alone"
    exit 0
  fi
fi

# Made without author or committer, so GitHub signs it as the App.
base_tree="$(gh api "repos/$GH_REPO/git/commits/$BASE_SHA" --jq .tree.sha)"
tree="$(jq -n --arg base "$base_tree" --rawfile lock "$UPDATE_DIR/flake.lock" \
  '{base_tree: $base, tree: [{path: "flake.lock", mode: "100644", type: "blob", content: $lock}]}' |
  gh api "repos/$GH_REPO/git/trees" --input - --jq .sha)"
commit="$(gh api "repos/$GH_REPO/git/commits" \
  -f message="$title" -f tree="$tree" -f "parents[]=$BASE_SHA" --jq .sha)"

# Compare-and-swap: moves the branch only if it still points where discover
# saw it (or still doesn't exist), so a commit pushed in between survives.
# It goes straight to the new commit, never through the base commit, which
# GitHub could take as the PR being merged.
# The $names are GraphQL variables.
# shellcheck disable=SC2016
update_refs='
  mutation($repo: ID!, $name: GitRefname!, $before: GitObjectID!, $after: GitObjectID!) {
    updateRefs(input: {repositoryId: $repo, refUpdates: [
      {name: $name, beforeOid: $before, afterOid: $after, force: true}
    ]}) { clientMutationId }
  }'
repo_id="$(gh api "repos/$GH_REPO" --jq .node_id)"
if ! gh api graphql -f query="$update_refs" -f repo="$repo_id" -f name="refs/heads/$branch" \
  -f before="${BRANCH_HEAD:-$no_ref}" -f after="$commit" > /dev/null; then
  now="$(gh api "repos/$GH_REPO/git/ref/heads/$branch" --jq .object.sha 2> /dev/null || true)"
  if [ "$now" = "$BRANCH_HEAD" ]; then
    exit 1
  fi
  # A rerun of this job after it moved the branch but failed before the PR:
  # the branch already holds this exact update, so only the PR is missing.
  if [ -z "$now" ] || [ "$(describe "$now")" != "$app web-flow $tree $BASE_SHA" ]; then
    echo "::warning::$branch changed since discovery; leaving it alone"
    exit 0
  fi
  echo "::notice::$branch already holds this update from an earlier attempt"
fi

# Only the PR discover found is edited; a new one is opened only when there
# was none, which push runs never get.
if [ -n "$PR_NUMBER" ]; then
  gh api --method PATCH "repos/$GH_REPO/pulls/$PR_NUMBER" \
    -f title="$title" -F body=@"$UPDATE_DIR/body.md" --jq .html_url
else
  gh api "repos/$GH_REPO/pulls" -f base=main -f head="$branch" \
    -f title="$title" -F body=@"$UPDATE_DIR/body.md" --jq .html_url
fi
