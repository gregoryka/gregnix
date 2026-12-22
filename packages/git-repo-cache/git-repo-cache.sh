# shellcheck shell=bash
# git-repo-cache: one store per machine of bare git repos, keyed by upstream
# URL. Adopted repos and their submodules borrow objects from it through
# alternates (`submodule.alternateLocation=superproject`), so each history is
# kept, and downloaded, once.
#
# Layout: <store>/<host>/<path>.git, plus `modules/<name>` symlinks in each
# store repo pointing at its submodules' store repos, which is where git looks
# for a submodule's alternate. The store never deletes objects: borrowing
# repos have no refs in it.

shopt -s nullglob

store=${GIT_REPO_CACHE:-${XDG_DATA_HOME:-$HOME/.local/share}/git-repo-cache}
if [[ -d $store ]]; then store=$(cd "$store" && pwd -P); fi
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/git-repo-cache
log_file=$state_dir/log
jobs=8

# Set while this script runs git, so our post-checkout hook stays out of the
# checkouts it makes itself.
hook_disabled=${GIT_REPO_CACHE_ACTIVE:-}
export GIT_REPO_CACHE_ACTIVE=1

fail_hint=
lock_fd=
quiet=0
added=0
downloaded=0
rewired=0
failed=0
hook_input=
# URL -> store key, for the temporary rewrites of the submodule clones.
declare -A rewrites=()
# Submodule git dir path relative to `.git/modules` -> store key.
declare -A relkeys=()
# Top-level submodule name -> URL set in the superproject's .git/config.
declare -A config_urls=()
declare -A pinned=() used=()
declare -a notes=() seed_bases=()

usage() {
  cat >&2 <<'EOF'
Usage: git-repo-cache <command> [args]

  adopt [--no-fetch] [--no-fsck] [--no-repack] [--no-claude] [<path>]
                     Make an existing repo, all its worktrees and their
                     submodules borrow from the store
  clone [--no-claude] [--no-root] [--commit <commit>] <url> [<dir>]
                     Fill the store, then clone from it (--commit: check out
                     <commit> detached instead of the default branch;
                     --no-root: leave the clone out of the daily sync)
  init [<worktree>]  Sync the store and check out a worktree's submodules from it
  sync [<worktree>] [<commit>]
                     Add whatever the submodules at <commit> need to the store
  fetch [<url>...]   Fetch the store repos of these upstreams (default: every
                     store repo) from upstream
  maintain [--full]  Incremental maintenance of every store repo (--full:
                     recompress them all; keeps unreachable objects)
  daily              fetch, sync each adopted repo's default branch, maintain
  doctor [--fix] [--fsck]
                     Check the store and the adopted repos

Hooks (installed by the git module and by adopt):
  post-checkout <old> <new> <flag>
  claude-worktree-create | claude-worktree-remove | claude-subagent-stop

The store is $GIT_REPO_CACHE, by default ~/.local/share/git-repo-cache.
EOF
  exit 2
}

log() {
  mkdir -p "$state_dir"
  printf '%(%F %T)T %s\n' -1 "$*" >>"$log_file"
}

say() {
  printf 'git-repo-cache: %s\n' "$*" >&2
  log "$*"
}

die() {
  say "error: $*"
  if [[ -n $fail_hint ]]; then say "$fail_hint"; fi
  exit 1
}

# Store changes worth a desktop notification: new upstreams, changed URLs.
note() {
  say "$*"
  notes+=("$*")
}

notify_notes() {
  ((${#notes[@]})) || return 0
  local msg=${notes[0]}
  if ((${#notes[@]} > 1)); then msg="$msg (+$((${#notes[@]} - 1)) more, see $log_file)"; fi
  if [[ -x /usr/bin/osascript ]]; then
    /usr/bin/osascript - "$msg" >/dev/null 2>&1 <<'EOF' || true
on run argv
  display notification (item 1 of argv) with title "git-repo-cache"
end run
EOF
  fi
  notes=()
}

lock_store() {
  [[ -z $lock_fd ]] || return 0
  mkdir -p "$store"
  store=$(cd "$store" && pwd -P)
  exec {lock_fd}>>"$store/.lock"
  if ! flock -n "$lock_fd"; then
    say "waiting for another git-repo-cache run to release the store"
    flock -w 3600 "$lock_fd" || die "timed out waiting for the store lock"
  fi
}

unlock_store() {
  if [[ -n $lock_fd ]]; then
    exec {lock_fd}>&-
    lock_fd=
  fi
}

trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

# `./x` and `../x` submodule URLs are relative to the parent's URL. Resolved
# the way git does, so the temporary rewrites match what git connects to.
resolve_url() { # parent-url url
  local base=${1%/} url=$2 sep=/
  case $url in
    ./* | ../*) ;;
    *)
      printf '%s' "$url"
      return 0
      ;;
  esac
  while :; do
    case $url in
      ./*) url=${url#./} ;;
      ../*)
        url=${url#../}
        [[ $base =~ ^(.*)([/:])[^/:]*$ ]] || die "can't resolve '$2' against '$1'"
        base=${BASH_REMATCH[1]}
        sep=${BASH_REMATCH[2]}
        ;;
      *) break ;;
    esac
  done
  printf '%s%s%s' "$base" "$sep" "$url"
}

# Store key of a URL: no scheme or user, the host's `:` as `/`, no `.git`,
# lowercase.
url_key() {
  local u
  u=$(trim "$1")
  if [[ $u =~ ^[A-Za-z][A-Za-z0-9+.-]*://(.*)$ ]]; then u=${BASH_REMATCH[1]}; fi
  if [[ $u =~ ^[^/@]+@(.*)$ ]]; then u=${BASH_REMATCH[1]}; fi
  if [[ $u =~ ^([^/:]+):(.*)$ ]]; then u=${BASH_REMATCH[1]}/${BASH_REMATCH[2]}; fi
  while [[ $u == /* ]]; do u=${u#/}; done
  u=${u%/}
  u=${u%.git}
  u=${u,,}
  if [[ -z $u || $u =~ (^|/)\.\.?(/|$) ]]; then die "can't derive a store key from the URL '$1'"; fi
  printf '%s' "$u"
}

is_local_url() {
  case $1 in
    /* | ./* | ../*) return 0 ;;
    *) return 1 ;;
  esac
}

repo_of() { printf '%s/%s.git' "$store" "$1"; }

# Git in a submodule git dir. Its core.worktree is the submodule's checkout,
# and git refuses to start there once that's gone (a submodule removed since).
gd_git() { git --git-dir="$1" --work-tree="$1" "${@:2}"; }

has_commit() { gd_git "$1" cat-file -e "$2^{commit}" 2>/dev/null; }

# Store repos hold full history, so a shallow or partial clone can't seed
# one or supply its commits.
complete_repo() {
  local -a promisor=("$1"/objects/pack/*.promisor)
  [[ -d $1/objects && ! -f $1/shallow ]] && ((${#promisor[@]} == 0))
}

# Whether a git dir's alternates point into the store, or at one store repo.
borrows() { # gitdir [store-repo]
  local f=$1/objects/info/alternates line
  [[ -f $f ]] || return 1
  while IFS= read -r line; do
    if [[ -n ${2:-} ]]; then
      [[ $line == "$2/objects" ]] && return 0
    elif [[ $line == "$store"/* ]]; then
      return 0
    fi
  done <"$f"
  return 1
}

adopted() { # common-dir
  borrows "$1" && [[ $(git --git-dir="$1" config submodule.alternateLocation) == superproject ]]
}

worktree_paths() { # any worktree: all worktrees of its repo, the main one first
  local line
  while IFS= read -r line; do
    if [[ $line == "worktree "* ]]; then printf '%s\n' "${line#worktree }"; fi
  done < <(git -C "$1" worktree list --porcelain)
}

main_worktree() {
  local -a w
  mapfile -t w < <(worktree_paths "$1")
  ((${#w[@]})) || die "$1 isn't in a git repo"
  printf '%s' "${w[0]}"
}

anchor_of() { # common-dir: the store repo of the superproject itself
  local origin
  origin=$(git --git-dir="$1" config remote.origin.url) || die "${1%/.git} has no origin remote"
  repo_of "$(url_key "$origin")"
}

# The remote's default branch, e.g. origin/master.
default_ref() {
  local ref b
  if ref=$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD); then
    printf '%s' "$ref"
    return 0
  fi
  for b in main master; do
    if git -C "$1" rev-parse -q --verify "refs/remotes/origin/$b" >/dev/null; then
      printf 'origin/%s' "$b"
      return 0
    fi
  done
  printf HEAD
}

store_repos() {
  [[ -d $store ]] || return 0
  find "$store" -mindepth 1 -type d -name '*.git' -prune -print0
}

roots() {
  if [[ -f $store/roots ]]; then cat "$store/roots"; fi
}

add_root() {
  local r
  while IFS= read -r r; do
    [[ $r == "$1" ]] && return 0
  done < <(roots)
  printf '%s\n' "$1" >>"$store/roots"
}

configure_repo() { # dir url
  local kv
  local -a g=(git --git-dir="$1")
  "${g[@]}" config remote.origin.url "$2"
  "${g[@]}" config --unset-all remote.origin.fetch || true
  "${g[@]}" config --add remote.origin.fetch '+refs/heads/*:refs/heads/*'
  "${g[@]}" config --add remote.origin.fetch '+refs/tags/*:refs/tags/*'
  for kv in remote.origin.tagOpt=--no-tags gc.auto=0 maintenance.auto=false gc.pruneExpire=never \
    fetch.prune=false fetch.writeCommitGraph=true core.logAllRefUpdates=false \
    pack.usePathWalk=true commitGraph.changedPaths=true commitGraph.changedPathsVersion=2; do
    "${g[@]}" config "${kv%%=*}" "${kv#*=}"
  done
}

# Creates the store repo for <key>, seeded from the first local repo among
# the sources (hardlinked packs, no network), or else downloaded.
create_repo() { # key url display sources...
  local key=$1 url=$2 disp=$3 dir tmp src='' s a b how
  shift 3
  dir=$(repo_of "$key")
  for s in "$@"; do
    if [[ -n $s ]] && complete_repo "$s"; then
      src=$s
      break
    fi
  done
  tmp=$dir.tmp
  rm -rf "$tmp"
  mkdir -p "${dir%/*}"
  # A source that borrows objects would hand its alternates to a local clone.
  # Reftable, because upstreams can have branches whose names differ only in
  # case, which the files ref format can't hold on a case-insensitive
  # filesystem.
  if [[ -n $src && ! -s $src/objects/info/alternates ]]; then
    git clone -q --bare --local --ref-format=reftable "$src" "$tmp"
  else
    git init -q --bare --ref-format=reftable "$tmp"
  fi
  configure_repo "$tmp" "$url"
  if [[ -n $src ]]; then
    # Most of a clone's history hangs off its remote-tracking branches.
    git --git-dir="$tmp" fetch -q --no-tags "$src" \
      '+refs/remotes/origin/*:refs/heads/*' '^refs/remotes/origin/HEAD' '+refs/tags/*:refs/tags/*'
    if b=$(gd_git "$src" symbolic-ref -q refs/remotes/origin/HEAD); then
      git --git-dir="$tmp" symbolic-ref HEAD "refs/heads/${b#refs/remotes/origin/}"
    fi
    how="seeded from ${src/#"$HOME"/\~}"
  else
    git --git-dir="$tmp" fetch -q origin || die "can't download $url"
    while IFS=$' \t' read -r a b _; do
      if [[ $a == ref: ]]; then
        git --git-dir="$tmp" symbolic-ref HEAD "$b"
        break
      fi
    done < <(git --git-dir="$tmp" ls-remote --symref origin HEAD)
    how=downloaded
    downloaded=$((downloaded + 1))
  fi
  mv "$tmp" "$dir"
  added=$((added + 1))
  if ((quiet)); then
    log "new upstream: $key ($disp) [$how]"
  else
    note "new upstream: $key ($disp, $(du -sh "$dir" | cut -f1)) [$how]"
  fi
}

ensure_link() { # link-repo name key display old-target created
  local link=$1/modules/$2 target
  target=$(repo_of "$3")
  [[ $5 != "$target" ]] || return 0
  mkdir -p "${link%/*}"
  ln -sfn "$target" "$link"
  if [[ -n $5 ]] && ((quiet)); then
    log "url changed: $4: ${5#"$store/"} -> $3.git"
  elif [[ -n $5 ]]; then
    note "url changed: $4: ${5#"$store/"} -> $3.git"
  elif ((quiet || $6)); then
    log "new submodule: $4 -> $3"
  else
    say "new submodule: $4 -> existing $3"
  fi
}

# Makes sure the store repo has the pinned commit, and keeps it reachable.
ensure_pin() { # key pin sources...
  local key=$1 pin=$2 dir s src=''
  shift 2
  [[ -z ${pinned[$key@$pin]:-} ]] || return 0
  dir=$(repo_of "$key")
  if ! has_commit "$dir" "$pin"; then
    for s in "$@"; do
      if [[ -n $s ]] && complete_repo "$s" && has_commit "$s" "$pin"; then
        src=$s
        break
      fi
    done
    if [[ -n $src ]]; then
      git -c uploadpack.allowAnySHA1InWant=true --git-dir="$dir" fetch -q --no-tags "$src" "+$pin:refs/pinned/$pin" ||
        die "can't copy commit $pin into $key from $src"
      log "copied pin $pin into $key from $src"
    else
      git --git-dir="$dir" fetch -q origin || die "can't fetch $key from upstream"
      if ! has_commit "$dir" "$pin"; then
        git --git-dir="$dir" fetch -q --no-tags origin "+$pin:refs/pinned/$pin" ||
          die "commit $pin of $key isn't on its upstream"
      fi
      say "fetched pin ${pin:0:12} into $key from upstream"
    fi
  fi
  git --git-dir="$dir" update-ref "refs/pinned/$pin" "$pin"
  pinned[$key@$pin]=1
}

# Prints name, path, URL and pinned commit of each submodule at <commit>,
# NUL-separated.
submodules_at() { # gitdir commit
  local gd=$1 commit=$2 kv k name type oid p
  local -A path=() url=() pin=()
  while IFS= read -r -d '' kv; do
    k=${kv%%$'\n'*}
    name=${k#submodule.}
    case $k in
      *.path) path[${name%.path}]=${kv#*$'\n'} ;;
      *.url) url[${name%.url}]=${kv#*$'\n'} ;;
    esac
  done < <(git --git-dir="$gd" config -z --blob "$commit:.gitmodules" --get-regexp '^submodule\..*\.(path|url)$' 2>/dev/null)
  ((${#path[@]})) || return 0
  while IFS=$' \t' read -r -d '' _ type oid p; do
    if [[ $type == commit ]]; then pin[$p]=$oid; fi
  done < <(git --literal-pathspecs --git-dir="$gd" ls-tree -z "$commit" -- "${path[@]}")
  for name in "${!path[@]}"; do
    p=${path[$name]}
    if [[ -n ${pin[$p]:-} && -n ${url[$name]:-} ]]; then
      printf '%s\0%s\0%s\0%s\0' "$name" "$p" "${url[$name]}" "${pin[$p]}"
    fi
  done
}

# Brings the store up to date for the submodule tree at <commit>, at every
# level: store repos, `modules/<name>` links and pins. Objects come from, in
# order: the repo a changed URL used to point at, the repo's own submodule git
# dirs, and only then the network.
walk() { # gitdir commit parent-url link-repo rel display-prefix
  local gd=$1 commit=$2 parent_url=$3 link_repo=$4 rel=$5 prefix=$6
  local i name path raw pin url key dir relp disp old b created
  local -a e sources
  mapfile -d '' -t e < <(submodules_at "$gd" "$commit")
  for ((i = 0; i + 3 < ${#e[@]}; i += 4)); do
    name=${e[i]} path=${e[i + 1]} raw=${e[i + 2]} pin=${e[i + 3]}
    url=$(resolve_url "$parent_url" "$raw")
    key=$(url_key "$url")
    dir=$(repo_of "$key")
    relp=${rel:+$rel/modules/}$name
    disp=${prefix:+$prefix/}$path
    rewrites[$url]=$key
    rewrites[$(trim "$url")]=$key
    if [[ -z $rel && -n ${config_urls[$name]:-} ]]; then rewrites[${config_urls[$name]}]=$key; fi
    relkeys[$relp]=$key
    old=$(readlink "$link_repo/modules/$name") || old=
    sources=("$old")
    for b in "${seed_bases[@]}"; do sources+=("$b/modules/$relp"); done
    created=0
    if [[ ! -d $dir ]]; then
      create_repo "$key" "$(trim "$url")" "$disp" "${sources[@]}"
      created=1
    fi
    ensure_link "$link_repo" "$name" "$key" "$disp" "$old" "$created"
    ensure_pin "$key" "$pin" "${sources[@]}"
    walk "$dir" "$pin" "$(trim "$url")" "$dir" "$relp" "$disp"
  done
}

# Everything git needs to clone the submodules at <commit> from the store,
# without network.
sync_repo() { # worktree commit
  local top=$1 commit=$2 common origin key anchor kv k
  common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
  origin=$(git --git-dir="$common" config remote.origin.url) || die "$top has no origin remote"
  origin=$(trim "$origin")
  is_local_url "$origin" && die "the origin of $top is a local path ($origin), not an upstream URL"
  key=$(url_key "$origin")
  anchor=$(repo_of "$key")
  seed_bases=("$common" "$common"/worktrees/*)
  config_urls=()
  while IFS= read -r -d '' kv; do
    k=${kv%%$'\n'*}
    k=${k#submodule.}
    config_urls[${k%.url}]=${kv#*$'\n'}
  done < <(git --git-dir="$common" config -z --local --get-regexp '^submodule\..*\.url$' || true)
  added=0
  downloaded=0
  if [[ ! -d $anchor ]]; then
    quiet=1
    create_repo "$key" "$origin" "${top##*/}" "$common"
  fi
  walk "$common" "$commit" "$origin" "$anchor" "" ""
  if ((added)); then say "$top: $added new store repos ($downloaded downloaded)"; fi
  notify_notes
}

# Checks out a worktree's submodules from the store: every upstream URL is
# rewritten to its store repo for this one command, and anything the rewrites
# miss fails instead of reaching the network.
update_submodules() { # worktree
  local top=$1 n=${GIT_CONFIG_COUNT:-0} url
  local -a vars=()
  for url in "${!rewrites[@]}"; do
    vars+=("GIT_CONFIG_KEY_$n=url.file://$(repo_of "${rewrites[$url]}").insteadOf" "GIT_CONFIG_VALUE_$n=$url")
    n=$((n + 1))
  done
  vars+=("GIT_CONFIG_KEY_$n=checkout.workers" "GIT_CONFIG_VALUE_$n=0" "GIT_CONFIG_COUNT=$((n + 1))" GIT_ALLOW_PROTOCOL=file)
  env "${vars[@]}" git -C "$top" submodule update --init --recursive --jobs "$jobs" >&2
}

init_worktree() { # worktree
  local top common
  top=$(git -C "$1" rev-parse --show-toplevel)
  [[ -f $top/.gitmodules ]] || return 0
  common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
  adopted "$common" || die "$top doesn't use the store; adopt it first: git-repo-cache adopt $top"
  fail_hint="the submodules of $top aren't initialized; once fixed, run: git-repo-cache init $top"
  lock_store
  sync_repo "$top" "$(git -C "$top" rev-parse HEAD)"
  unlock_store
  say "checking out the submodules of $top from the store"
  # The shared .git/config keeps the URLs of whichever worktree initialized
  # a submodule first; clones should get the URL at this commit.
  git -C "$top" submodule --quiet sync --recursive
  update_submodules "$top" || die "git submodule update failed"
  fail_hint=
}

# On a branch switch, only check (fast, no network) that the store has what
# the new commit's submodules need.
check_switch() { # common old new
  local common=$1 all=0 ma mb path origin anchor i name raw pin key target
  local -A changed=()
  local -a e missing=()
  while IFS=$' \t' read -r ma mb _ _ _ path; do
    if [[ $path == .gitmodules ]]; then
      all=1
    elif [[ $ma == :160000 || $mb == 160000 ]]; then
      changed[$path]=1
    fi
  done < <(git --git-dir="$common" diff --raw --no-renames "$2" "$3")
  ((all || ${#changed[@]})) || return 0
  origin=$(trim "$(git --git-dir="$common" config remote.origin.url)")
  anchor=$(repo_of "$(url_key "$origin")")
  mapfile -d '' -t e < <(submodules_at "$common" "$3")
  for ((i = 0; i + 3 < ${#e[@]}; i += 4)); do
    name=${e[i]} path=${e[i + 1]} raw=${e[i + 2]} pin=${e[i + 3]}
    ((all)) || [[ -n ${changed[$path]:-} ]] || continue
    key=$(url_key "$(resolve_url "$origin" "$raw")")
    target=$(repo_of "$key")
    if [[ $(readlink "$anchor/modules/$name") != "$target" ]] || ! has_commit "$target" "$pin"; then
      missing+=("$path")
    fi
  done
  if ((${#missing[@]})); then
    say "the store lacks what ${#missing[@]} submodule(s) at this commit need (${missing[0]}, ...); before updating them, run: git-repo-cache sync"
  fi
}

cmd_post_checkout() { # old new flag
  [[ -z $hook_disabled && ${3:-} == 1 ]] || return 0
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_PREFIX
  local -a info
  # The hook is global, and submodule clones run it too.
  mapfile -t info < <(git rev-parse --path-format=absolute --git-common-dir --show-superproject-working-tree 2>/dev/null)
  ((${#info[@]} == 1)) || return 0
  adopted "${info[0]}" || return 0
  if [[ $1 =~ ^0+$ ]]; then
    init_worktree .
  else
    check_switch "${info[0]}" "$1" "$2" || true
  fi
}

cmd_sync() { # [worktree] [commit]
  local top commit
  top=$(git -C "${1:-.}" rev-parse --show-toplevel)
  commit=$(git -C "$top" rev-parse "${2:-HEAD}^{commit}")
  adopted "$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)" ||
    die "$top doesn't use the store; adopt it first: git-repo-cache adopt $top"
  lock_store
  sync_repo "$top" "$commit"
}

# Git doesn't use commit graphs in shallow repos (`submodule.<name>.shallow`),
# but fsck checks the store's graph against their cut-off parents and fails.
fsck_ok() {
  local -a c=()
  if [[ -f $1/shallow ]]; then c=(-c core.commitGraph=false); fi
  gd_git "$1" "${c[@]}" fsck --connectivity-only --no-dangling --no-progress >/dev/null 2>&1
}

# Points a submodule git dir at its store repo and drops its own copies of
# the objects found there.
rewire() { # gitdir key fsck
  local gd=$1 dir
  dir=$(repo_of "$2")
  gd_git "$gd" config submodule.alternateLocation superproject || return 1
  borrows "$gd" "$dir" && return 0
  if (($3)) && ! fsck_ok "$gd"; then
    say "skipped $gd: fsck fails before rewiring"
    return 1
  fi
  printf '%s\n' "$dir/objects" >>"$gd/objects/info/alternates"
  if ! { gd_git "$gd" repack -a -d -l -q && gd_git "$gd" prune-packed; }; then
    say "repack failed in $gd"
    return 1
  fi
  # The repack drops unreachable commits that a commit graph may still list.
  if [[ -e $gd/objects/info/commit-graph || -d $gd/objects/info/commit-graphs ]] &&
    ! gd_git "$gd" commit-graph write --reachable --no-progress; then
    say "can't rewrite the commit graph in $gd"
    return 1
  fi
  if (($3)) && ! fsck_ok "$gd"; then
    say "fsck fails in $gd after rewiring it"
    return 1
  fi
  log "rewired $gd -> $2"
  rewired=$((rewired + 1))
}

find_gitdirs() { # dir: submodule git dirs below it, at any depth
  local d
  for d in "$1"/*/; do
    d=${d%/}
    [[ ! -L $d ]] || continue
    if [[ -f $d/HEAD && -d $d/objects ]]; then
      printf '%s\0' "$d"
      find_gitdirs "$d/modules"
    else
      find_gitdirs "$d"
    fi
  done
}

# Syncs the store with a worktree's HEAD, then points every submodule git dir
# of that worktree at its store repo.
adopt_worktree() { # worktree fsck
  local wt=$1 base gd rel key url
  local -a gitdirs
  say "syncing the store with $wt"
  relkeys=()
  sync_repo "$wt" "$(git -C "$wt" rev-parse HEAD)"
  base=$(git -C "$wt" rev-parse --absolute-git-dir)/modules
  mapfile -d '' -t gitdirs < <(find_gitdirs "$base")
  for gd in "${gitdirs[@]}"; do
    rel=${gd#"$base/"}
    key=${relkeys[$rel]:-}
    if [[ -z $key ]]; then
      # Not in the submodule tree at HEAD (e.g. removed since): go by its origin.
      url=$(gd_git "$gd" config remote.origin.url) || url=
      url=$(trim "$url")
      if [[ -z $url ]] || is_local_url "$url"; then
        say "skipped $gd: not a submodule at HEAD, and its origin isn't an upstream URL"
        failed=$((failed + 1))
        continue
      fi
      key=$(url_key "$url")
      if [[ ! -d $(repo_of "$key") ]]; then create_repo "$key" "$url" "$rel" "$gd"; fi
    fi
    used[$key]=1
    rewire "$gd" "$key" "$2" || failed=$((failed + 1))
  done
  for key in "${relkeys[@]}"; do used[$key]=1; done
}

claude_settings() { # main-worktree common-dir
  local f=$1/.claude/settings.local.json
  mkdir -p "${f%/*}" "$2/info"
  [[ -s $f ]] || printf '{}\n' >"$f"
  jq '
    def hook($sub; $timeout):
      {hooks: [{type: "command", command: "git-repo-cache \($sub)", timeout: $timeout}]};
    def mine: (.command // "") | startswith("git-repo-cache claude-");
    def set($event; $sub; $timeout):
      .hooks[$event] = ((.hooks[$event] // [])
        | map(.hooks |= map(select(mine | not)) | select(.hooks | length > 0)))
        + [hook($sub; $timeout)];
    .hooks //= {}
    | set("WorktreeCreate"; "claude-worktree-create"; 3600)
    | set("WorktreeRemove"; "claude-worktree-remove"; 600)
    | set("SubagentStop"; "claude-subagent-stop"; 600)
  ' "$f" >"$f.tmp"
  mv "$f.tmp" "$f"
  if ! git -C "$1" check-ignore -q .claude/settings.local.json; then
    printf '%s\n' /.claude/settings.local.json >>"$2/info/exclude"
  fi
}

# Recomputes every delta (`-f`, with --path-walk): store repos arrive packed
# by GitHub or by the clones they were seeded from (icu: 5.7 GB, 0.5 GB
# recomputed). Keeps unreachable objects, and writes the commit graph with
# changed-path Bloom filters. Once per repo, unless forced.
full_repack() { # store-repo [force]
  [[ -n ${2:-} || $(git --git-dir="$1" config repocache.recompressed) != true ]] || return 0
  log "full repack of ${1#"$store/"}"
  if git --git-dir="$1" repack -a -d -f -b -q --path-walk --cruft --cruft-expiration=never --write-midx &&
    git --git-dir="$1" commit-graph write --reachable --changed-paths --no-progress; then
    git --git-dir="$1" config repocache.recompressed true
  else
    say "repack failed: ${1#"$store/"}"
  fi
}

fetch_one() { # store-repo
  local out
  if out=$(git --git-dir="$1" fetch -q origin 2>&1); then
    log "fetched ${1#"$store/"}"
  else
    say "fetch failed: ${1#"$store/"}: ${out//$'\n'/ }"
    return 1
  fi
}

fetch_repos() { # store-repos...
  local d running=0 bad=0
  for d in "$@"; do
    git --git-dir="$d" config remote.origin.url >/dev/null || continue
    fetch_one "$d" &
    running=$((running + 1))
    if ((running >= jobs)); then
      wait -n || bad=$((bad + 1))
      running=$((running - 1))
    fi
  done
  while ((running > 0)); do
    wait -n || bad=$((bad + 1))
    running=$((running - 1))
  done
  ((bad == 0))
}

cmd_adopt() {
  local fetch=1 fsck=1 repack=1 claude=1 path=. top common anchor wt key d commit
  local -a worktrees dirs
  while (($#)); do
    case $1 in
      --no-fetch) fetch=0 ;;
      --no-fsck) fsck=0 ;;
      --no-repack) repack=0 ;;
      --no-claude) claude=0 ;;
      -*) usage ;;
      *) path=$1 ;;
    esac
    shift
  done
  top=$(main_worktree "$path")
  common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
  lock_store
  anchor=$(anchor_of "$common")
  quiet=1
  mapfile -t worktrees < <(worktree_paths "$top")
  for wt in "${worktrees[@]}"; do
    if [[ -d $wt ]]; then adopt_worktree "$wt" "$fsck"; fi
  done
  git --git-dir="$common" config submodule.alternateLocation superproject
  borrows "$common" "$anchor" || printf '%s\n' "$anchor/objects" >>"$common/objects/info/alternates"
  # Worktrees on either side of a URL change re-point the same `modules/`
  # link; leave the links as the default branch has them, like `daily` does.
  if commit=$(git --git-dir="$anchor" rev-parse -q --verify 'HEAD^{commit}'); then
    sync_repo "$top" "$commit"
  fi
  for wt in "${worktrees[@]}"; do
    if [[ -d $wt ]]; then git -C "$wt" submodule --quiet sync --recursive; fi
  done
  add_root "$top"
  if ((claude)); then claude_settings "$top" "$common"; fi
  say "adopted $top: $rewired submodule git dirs rewired, $failed failed"
  dirs=("$anchor")
  for key in "${!used[@]}"; do dirs+=("$(repo_of "$key")"); done
  if ((fetch)); then
    say "fetching ${#dirs[@]} store repos from upstream"
    fetch_repos "${dirs[@]}" || say "some fetches failed; the daily run retries them"
  fi
  if ((repack)); then
    say "recompressing the store repos (once per repo; icu takes minutes)"
    for d in "${dirs[@]}"; do full_repack "$d"; done
  fi
  ((failed == 0))
}

cmd_clone() {
  local claude=1 root=1 commit='' sha url='' dir='' key anchor top base n
  local -a checkout=()
  while (($#)); do
    case $1 in
      --no-claude) claude=0 ;;
      --no-root) root=0 ;;
      --commit)
        (($# > 1)) || usage
        commit=$2
        shift
        ;;
      -*) usage ;;
      *) if [[ -z $url ]]; then url=$1; else dir=$1; fi ;;
    esac
    shift
  done
  [[ -n $url ]] || usage
  url=$(trim "$url")
  is_local_url "$url" && die "clone needs an upstream URL, not a local path"
  base=${url%/}
  base=${base%.git}
  dir=${dir:-${base##*[/:]}}
  [[ ! -e $dir ]] || die "$dir already exists"
  key=$(url_key "$url")
  lock_store
  anchor=$(repo_of "$key")
  if [[ -d $anchor ]]; then
    fetch_one "$anchor" || die "can't fetch $url"
  else
    create_repo "$key" "$url" "$dir"
  fi
  if [[ -n $commit ]]; then
    sha=$(git --git-dir="$anchor" rev-parse -q --verify "$commit^{commit}") || die "$url has no commit $commit"
    commit=$sha
    checkout=(--no-checkout)
  fi
  n=${GIT_CONFIG_COUNT:-0}
  env GIT_CONFIG_COUNT=$((n + 1)) "GIT_CONFIG_KEY_$n=url.file://$anchor.insteadOf" "GIT_CONFIG_VALUE_$n=$url" \
    GIT_ALLOW_PROTOCOL=file git clone -q --reference "$anchor" "${checkout[@]}" "$url" "$dir"
  top=$(cd "$dir" && pwd -P)
  if [[ -n $commit ]]; then git -C "$top" -c checkout.workers=0 checkout -q --detach "$commit"; fi
  git -C "$top" config submodule.alternateLocation superproject
  sync_repo "$top" "$(git -C "$top" rev-parse HEAD)"
  if ((root)); then add_root "$top"; fi
  unlock_store
  if [[ -f $top/.gitmodules ]]; then update_submodules "$top"; fi
  if ((claude)); then claude_settings "$top" "$top/.git"; fi
  say "cloned $url into $top"
}

cmd_fetch() { # [url...]
  local url d
  local -a dirs=()
  lock_store
  for url in "$@"; do
    d=$(repo_of "$(url_key "$url")")
    [[ -d $d ]] || die "the store has no repo for $url"
    dirs+=("$d")
  done
  if ((!$#)); then mapfile -d '' -t dirs < <(store_repos); fi
  fetch_repos "${dirs[@]}"
}

maintain_all() { # [--full]
  local d
  local -a dirs
  mapfile -d '' -t dirs < <(store_repos)
  for d in "${dirs[@]}"; do
    if [[ ${1:-} == --full ]]; then
      full_repack "$d" force
    else
      git --git-dir="$d" maintenance run --quiet \
        --task=loose-objects --task=incremental-repack --task=commit-graph --task=pack-refs ||
        say "maintenance failed: ${d#"$store/"}"
    fi
  done
}

cmd_maintain() {
  lock_store
  maintain_all "$@"
}

cmd_daily() {
  local root anchor commit
  local -a dirs rs
  [[ -d $store ]] || return 0
  export GIT_TERMINAL_PROMPT=0
  lock_store
  mapfile -d '' -t dirs < <(store_repos)
  fetch_repos "${dirs[@]}" || say "some fetches failed"
  mapfile -t rs < <(roots)
  for root in "${rs[@]}"; do
    if [[ ! -d $root ]]; then
      say "adopted repo $root is gone; 'git-repo-cache doctor --fix' drops it"
      continue
    fi
    anchor=$(anchor_of "$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)")
    if ! commit=$(git --git-dir="$anchor" rev-parse -q --verify 'HEAD^{commit}'); then
      say "$root: its store repo has no default branch"
      continue
    fi
    # In the background so that errexit applies; a failure skips this repo only.
    sync_repo "$root" "$commit" &
    wait "$!" || say "sync failed for $root"
  done
  maintain_all
}

check_alternates() { # gitdir
  local line bad=0
  [[ -f $1/objects/info/alternates ]] || return 0
  while IFS= read -r line; do
    [[ -n $line && $line != \#* ]] || continue
    [[ $line == /* ]] || line=$1/objects/$line
    if [[ ! -d $line ]]; then
      echo "  missing alternate $line (in $1)"
      bad=1
    fi
  done <"$1/objects/info/alternates"
  return "$bad"
}

cmd_doctor() {
  local fix=0 fsck=0 a problems=0 d root common wt gd
  local -a dirs rs keep worktrees gitdirs loose
  for a in "$@"; do
    case $a in
      --fix) fix=1 ;;
      --fsck) fsck=1 ;;
      *) usage ;;
    esac
  done
  if [[ ! -d $store ]]; then
    echo "no store at $store"
    return 0
  fi
  if ((fix)); then lock_store; fi
  mapfile -d '' -t dirs < <(store_repos)
  echo "store: $store (${#dirs[@]} repos)"
  for d in "${dirs[@]}"; do
    if [[ -s $d/objects/info/alternates ]]; then
      echo "  ${d#"$store/"} borrows objects itself; store repos must be self-contained"
      problems=$((problems + 1))
    fi
    if [[ $(git --git-dir="$d" config gc.pruneExpire) != never ]]; then
      echo "  ${d#"$store/"}: gc.pruneExpire isn't 'never'"
      problems=$((problems + 1))
      if ((fix)); then configure_repo "$d" "$(git --git-dir="$d" config remote.origin.url)"; fi
    fi
  done
  mapfile -t rs < <(roots)
  keep=()
  for root in "${rs[@]}"; do
    if [[ ! -d $root ]]; then
      echo "gone: $root"
      problems=$((problems + 1))
      continue
    fi
    keep+=("$root")
    echo "repo: $root"
    common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)
    if ! adopted "$common"; then
      echo "  doesn't use the store: no alternate into it, or no submodule.alternateLocation=superproject"
      problems=$((problems + 1))
    fi
    check_alternates "$common" || problems=$((problems + 1))
    mapfile -t worktrees < <(worktree_paths "$root")
    for wt in "${worktrees[@]}"; do
      [[ -d $wt ]] || continue
      loose=()
      mapfile -d '' -t gitdirs < <(find_gitdirs "$(git -C "$wt" rev-parse --absolute-git-dir)/modules")
      for gd in "${gitdirs[@]}"; do
        if borrows "$gd"; then
          check_alternates "$gd" || problems=$((problems + 1))
          if ((fsck)) && ! fsck_ok "$gd"; then
            echo "  fsck fails: ${gd#"$common/"}"
            problems=$((problems + 1))
          fi
        else
          loose+=("$gd")
          echo "  not borrowing: ${gd#"$common/"} ($(du -sh "$gd/objects" | cut -f1))"
          problems=$((problems + 1))
        fi
      done
      if ((fix && ${#loose[@]})); then adopt_worktree "$wt" 1; fi
    done
    if ! jq -e 'any(.hooks.WorktreeCreate[]?.hooks[]?; .command == "git-repo-cache claude-worktree-create")' \
      "$root/.claude/settings.local.json" >/dev/null 2>&1; then
      echo "  no Claude Code worktree hooks in .claude/settings.local.json (adopt writes them)"
    fi
  done
  if ((fix)) && [[ -f $store/roots ]]; then
    if ((${#keep[@]})); then printf '%s\n' "${keep[@]}" >"$store/roots"; else : >"$store/roots"; fi
  fi
  if ((fix)); then
    echo "fixed what could be: $rewired git dirs rewired, $failed failed; rerun doctor to check"
  elif ((problems)); then
    echo "$problems problem(s); 'git-repo-cache doctor --fix' rewires git dirs and drops gone repos"
  else
    echo "ok"
  fi
  ((problems == 0 || fix))
}

copy_worktreeinclude() { # main-worktree new-worktree
  [[ -f $1/.worktreeinclude ]] || return 0
  # Gitignored files matching .worktreeinclude, as Claude Code copies them
  # (symlinks too, which Claude skips).
  comm -z -12 \
    <(git -C "$1" ls-files -z --others --ignored --exclude-from=.worktreeinclude | sort -z) \
    <(git -C "$1" ls-files -z --others --ignored --exclude-standard | sort -z) |
    rsync -a --from0 --files-from=- "$1/" "$2/"
}

# Replaces Claude Code's own worktree creation, which runs git with every
# hook disabled: the same branch, base and copied files, plus the submodules.
cmd_claude_worktree_create() {
  local name cwd top common dir base
  name=$(jq -r '.name // empty' <<<"$hook_input")
  cwd=$(jq -r '.cwd // empty' <<<"$hook_input")
  [[ $name =~ ^[A-Za-z0-9._/-]+$ && ! $name =~ (^|/)\.\.?(/|$) ]] || die "invalid worktree name '$name'"
  top=$(main_worktree "${cwd:-.}")
  common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
  dir=$top/.claude/worktrees/$name
  if [[ ! -e $dir/.git ]]; then
    base=$(git -C "$top" rev-parse "$(default_ref "$top")^{commit}")
    git -C "$top" -c checkout.workers=0 worktree add -q --no-track -B "worktree-$name" "$dir" "$base" >&2
    copy_worktreeinclude "$top" "$dir"
  fi
  if adopted "$common"; then init_worktree "$dir"; fi
  (cd "$dir" && pwd -P)
}

delete_branch_if_merged() { # main-worktree branch
  local n
  [[ $2 == worktree-* ]] || return 0
  n=$(git -C "$1" rev-list --count "$(default_ref "$1")..$2" 2>/dev/null) || return 0
  if ((n == 0)); then git -C "$1" branch -q -D "$2"; fi
}

cmd_claude_worktree_remove() {
  local dir top branch
  dir=$(jq -r '.worktree_path // empty' <<<"$hook_input")
  [[ -n $dir ]] || die "no worktree_path in the hook input"
  [[ -e $dir/.git ]] || return 0
  top=$(main_worktree "$dir")
  branch=$(git -C "$dir" symbolic-ref -q --short HEAD) || branch=
  # A worktree with submodules always needs --force.
  git -C "$top" worktree remove --force "$dir"
  delete_branch_if_merged "$top" "$branch"
}

# Claude Code never runs WorktreeRemove for the worktrees of subagents when
# a hook created them. Remove them as its default does: only when the
# subagent left neither changes nor commits.
cmd_claude_subagent_stop() {
  local id cwd top dir n
  id=$(jq -r '.agent_id // empty' <<<"$hook_input")
  cwd=$(jq -r '.cwd // empty' <<<"$hook_input")
  [[ $id =~ ^[A-Za-z0-9._-]+$ ]] || return 0
  git -C "${cwd:-.}" rev-parse --git-dir >/dev/null 2>&1 || return 0
  top=$(main_worktree "${cwd:-.}")
  dir=$top/.claude/worktrees/agent-$id
  [[ -e $dir/.git ]] || return 0
  if [[ -n $(git -C "$dir" status --porcelain) ]]; then
    log "kept $dir: the subagent left changes"
    return 0
  fi
  n=$(git -C "$top" rev-list --count "$(default_ref "$top")..worktree-agent-$id")
  if ((n)); then
    log "kept $dir: the subagent left commits"
    return 0
  fi
  git -C "$top" worktree remove --force "$dir"
  git -C "$top" branch -q -D "worktree-agent-$id"
  log "removed $dir and its branch: the subagent left no changes"
}

cmd=${1:-}
shift || true
case $cmd in
  post-checkout) cmd_post_checkout "$@" ;;
  init) init_worktree "${1:-.}" ;;
  sync) cmd_sync "$@" ;;
  adopt) cmd_adopt "$@" ;;
  clone) cmd_clone "$@" ;;
  fetch) cmd_fetch "$@" ;;
  maintain) cmd_maintain "$@" ;;
  daily) cmd_daily ;;
  doctor) cmd_doctor "$@" ;;
  claude-worktree-create)
    hook_input=$(cat)
    cmd_claude_worktree_create
    ;;
  claude-worktree-remove)
    hook_input=$(cat)
    cmd_claude_worktree_remove
    ;;
  claude-subagent-stop)
    # Must never fail: that would keep the subagent from stopping. In the
    # background so that errexit still applies inside.
    hook_input=$(cat)
    cmd_claude_subagent_stop &
    wait "$!" || true
    ;;
  -h | --help | help) usage ;;
  *) usage ;;
esac
