{
  lib,
  writeShellApplication,
  coreutils,
  findutils,
  flock,
  git,
  jq,
  rsync,
  ...
}:
writeShellApplication {
  name = "git-repo-cache";
  runtimeInputs = [
    coreutils
    findutils
    flock
    git
    jq
    rsync
  ];
  text = builtins.readFile ./git-repo-cache.sh;

  meta = {
    description = "Per-machine store of bare git repos, keyed by upstream URL, that opted-in repos and their submodules borrow objects from";
    mainProgram = "git-repo-cache";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
}
