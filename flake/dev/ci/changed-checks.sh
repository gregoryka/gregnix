#!/usr/bin/env bash
# Prints {"<system>": ["<check>", ...]}: every check, or with a base ref only
# the checks whose derivation differs from the base's. treefmt and nix-unit
# read the whole source and give the same result on every system, so they
# are listed for x86_64-linux only.

base_ref="${1:-}"

drv_paths() {
  nix eval --json "$1#checks" --apply 'builtins.mapAttrs (_: builtins.mapAttrs (_: c: c.drvPath))'
}

base_drvs='{}'
if [ -n "$base_ref" ]; then
  base="$(mktemp -d)"
  trap 'git worktree remove --force "$base"' EXIT
  git worktree add --quiet --detach "$base" "$base_ref"
  base_drvs="$(drv_paths "$base")"
fi

drv_paths . | jq -c --argjson base "$base_drvs" '
  with_entries(.key as $system | .value |= [
    to_entries[]
    | select(.value != $base[$system][.key])
    | .key
    | select($system == "x86_64-linux" or (IN("treefmt", "nix-unit") | not))
  ])'
