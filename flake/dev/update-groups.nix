{ inputs, lib, ... }:
let
  # Flake inputs that move together in one update PR. The updater reads this
  # with `nix eval --json .#updateGroups`.
  updateGroups = {
    core = [
      "flake-parts"
      "home-manager"
      "nix-darwin"
      "nix-index-database"
      "nixpkgs"
      "sops-nix"
    ];
    dev = [
      "git-hooks-nix"
      "nix-unit"
      "treefmt-nix"
    ];
    llm-agents = [ "llm-agents" ];
    nixos = [
      "disko"
      "lanzaboote"
    ];
    nur = [ "nur" ];
    vicinae = [ "vicinae" ];
  };

  directInputs = lib.attrNames (removeAttrs inputs [ "self" ]);
  groupedInputs = lib.unique (lib.concatLists (lib.attrValues updateGroups));
  groupsOf = input: lib.attrNames (lib.filterAttrs (_: lib.elem input) updateGroups);

  problemFor =
    input:
    let
      groups = groupsOf input;
    in
    if groups == [ ] then
      [ "input ${input} is in no update group" ]
    else if lib.length groups > 1 then
      [ "input ${input} is in several update groups: ${lib.concatStringsSep ", " groups}" ]
    else
      [ ];
  problems =
    lib.concatMap problemFor directInputs
    ++ map (input: "update groups list ${input}, which is not a flake input") (
      lib.subtractLists directInputs groupedInputs
    );
in
{
  flake = { inherit updateGroups; };

  perSystem =
    { pkgs, ... }:
    {
      checks.update-groups = pkgs.runCommand "update-groups" { } (
        if problems == [ ] then
          "touch $out"
        else
          ''
            printf '%s\n' ${lib.escapeShellArgs problems} >&2
            exit 1
          ''
      );
    };
}
