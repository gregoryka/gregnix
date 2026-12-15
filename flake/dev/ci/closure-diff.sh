#!/usr/bin/env bash
# CHECKS_SYSTEM: the system whose checks to build and compare.

base_ref="${1:?usage: closure-diff <base-ref>}"

closure_drvs() {
  nix eval --json "$1#checks.$CHECKS_SYSTEM" --apply \
    'c: builtins.mapAttrs (_: d: d.drvPath) (builtins.removeAttrs c (builtins.filter (n: builtins.match "(darwin|nixos|home)-.*" n == null) (builtins.attrNames c)))'
}
build() {
  nix build --no-link --print-out-paths "$1#checks.$CHECKS_SYSTEM.\"$2\""
}

base="$(mktemp -d)"
trap 'git worktree remove --force "$base"' EXIT
git worktree add --quiet --detach "$base" "$base_ref"
base_drvs="$(closure_drvs "$base")"
new_drvs="$(closure_drvs .)"

echo "## Closure changes ($CHECKS_SYSTEM)"
jq -r 'keys[]' <<<"$new_drvs" | while read -r name; do
  echo
  echo "### \`$name\`"
  old_drv="$(jq -r --arg n "$name" '.[$n] // empty' <<<"$base_drvs")"
  if [ -z "$old_drv" ]; then
    echo "New check; nothing to compare against."
    continue
  fi
  if [ "$old_drv" = "$(jq -r --arg n "$name" '.[$n]' <<<"$new_drvs")" ]; then
    echo "No changes."
    continue
  fi
  new="$(build . "$name")"
  old="$(build "$base" "$name")"
  echo '```'
  dix --color=never diff "$old" "$new"
  echo '```'
done
