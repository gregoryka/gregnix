{ inputs }:
let
  inherit (inputs.nixpkgs.lib)
    filterAttrs
    hasSuffix
    mapAttrs'
    optionalAttrs
    ;

  patchesRoot = ../../patches;

  mkInputPatches =
    inputName:
    let
      patchDir = patchesRoot + "/${inputName}";
    in
    if builtins.pathExists patchDir then
      map (patchName: patchDir + "/${patchName}") (
        builtins.filter (patchName: hasSuffix ".patch" patchName) (
          builtins.attrNames (builtins.readDir patchDir)
        )
      )
    else
      [ ];

  normalizeExtraInputPatches =
    pkgs: patches:
    let
      # Accept direct patch paths/derivations, `pkgs: [ ... ]`, or fetchpatch2
      # specs with url/hash. Set `fetcher = "fetchpatch"` to override.
      patchList = if builtins.isFunction patches then patches pkgs else patches;
      mkPatch =
        patch:
        if builtins.isAttrs patch && patch ? url then
          let
            fetcher = patch.fetcher or "fetchpatch2";
            fetchPatch = if builtins.isString fetcher then pkgs.${fetcher} else fetcher;
          in
          fetchPatch (removeAttrs patch [ "fetcher" ])
        else
          patch;
    in
    map mkPatch patchList;

  mkExtraInputPatches =
    {
      pkgs,
      inputName,
      extraInputPatches ? { },
    }:
    let
      patchFile = patchesRoot + "/${inputName}/default.nix";
      filePatches =
        if builtins.pathExists patchFile then
          import patchFile {
            inherit pkgs;
            inherit (pkgs) lib;
          }
        else
          [ ];
      configuredPatches = extraInputPatches.${inputName} or [ ];
    in
    normalizeExtraInputPatches pkgs filePatches ++ normalizeExtraInputPatches pkgs configuredPatches;

  mkInputPatchList =
    {
      pkgs,
      inputName,
      extraInputPatches ? { },
    }:
    mkInputPatches inputName
    ++ mkExtraInputPatches {
      inherit pkgs inputName extraInputPatches;
    };

  mkPatchedSource =
    {
      pkgs,
      inputName,
      src ? inputs.${inputName},
      extraInputPatches ? { },
      patches ? mkInputPatchList {
        inherit pkgs inputName extraInputPatches;
      },
    }:
    if patches == [ ] then
      src
    else
      pkgs.applyPatches {
        name = "${inputName}-patched";
        inherit src patches;
      };

  mkPatchedFlake =
    {
      pkgs,
      inputName,
      input ? inputs.${inputName},
      flakeInputs,
      extraInputPatches ? { },
      # Re-import the flake even without own patches, for inputs whose
      # outputs close over a patched dependency in `flakeInputs` that the
      # locked input would otherwise miss.
      force ? false,
    }:
    let
      patches = mkInputPatchList {
        inherit pkgs inputName extraInputPatches;
      };
      patchedSrc = mkPatchedSource {
        inherit pkgs inputName;
        src = input;
        inherit patches;
      };
      patchedFlake = {
        # Plain store-path string, matching real flake inputs; module-system
        # uniqueness checks (e.g. nix.registry pins) compare definition
        # values, and equal strings pass where derivation attrsets cannot.
        outPath = "${patchedSrc}";
        rev = input.rev or null;
        shortRev = input.shortRev or "patched";
      }
      // (import "${patchedSrc}/flake.nix").outputs (
        flakeInputs
        // {
          self = patchedFlake;
        }
      );
    in
    if patches == [ ] && !force then input else patchedFlake;

  mkPatchedInputs =
    {
      system,
      bootstrapInputName ? "nixpkgs",
      extraInputPatches ? { },
      patchableInputs ? [
        "nixpkgs"
        "home-manager"
        "nix-darwin"
      ],
    }:
    let
      enabled = inputName: builtins.elem inputName patchableInputs && builtins.hasAttr inputName inputs;
      bootstrapPkgs = inputs.${bootstrapInputName}.legacyPackages.${system};
      mkPatchedFlakeInput =
        inputName: flakeInputs:
        mkPatchedFlake {
          pkgs = bootstrapPkgs;
          inherit inputName flakeInputs;
          input = inputs.${inputName};
          inherit extraInputPatches;
        };
      patched = rec {
        nixpkgs = mkPatchedFlakeInput "nixpkgs" { };
        home-manager = mkPatchedFlake {
          pkgs = bootstrapPkgs;
          inputName = "home-manager";
          flakeInputs = {
            inherit nixpkgs;
          };
          inherit extraInputPatches;
        };
        nix-darwin = mkPatchedFlake {
          pkgs = bootstrapPkgs;
          inputName = "nix-darwin";
          flakeInputs = {
            inherit nixpkgs;
          };
          inherit extraInputPatches;
        };
      };
    in
    inputs
    // optionalAttrs (enabled "nixpkgs") {
      inherit (patched) nixpkgs;
    }
    // optionalAttrs (enabled "home-manager") {
      inherit (patched) home-manager;
    }
    // optionalAttrs (enabled "nix-darwin") {
      inherit (patched) nix-darwin;
    };

  # Exposes local packages/<name>/package.nix definitions under
  # pkgs.gregnix.<name>. lib.fix lets sibling packages depend on each other
  # by name; inputs is passed through for packages that need flake inputs.
  packagesOverlay =
    final: prev:
    let
      directory = ../../packages;
      packageFunctions = prev.lib.filesystem.packagesFromDirectoryRecursive {
        inherit directory;
        callPackage = file: _args: import file;
      };
    in
    {
      gregnix = prev.lib.fix (
        self:
        prev.lib.mapAttrs (
          _name: func: final.callPackage func (self // { inherit inputs; })
        ) packageFunctions
      );
    };

  mkNixpkgsConfig = _flake: {
    overlays = [ packagesOverlay ];
    config = {
      allowUnfree = true;
    };
  };

  fileLib = import ../file {
    inherit inputs;
    self = ../..;
  };

  /**
    Shared Home Manager modules used by both standalone (mkHome) and integrated
    (mkDarwin, mkNixos) paths. Single source of truth to prevent drift.
  */
  hmSharedModules = [
    inputs.sops-nix.homeManagerModules.sops
    inputs.nix-index-database.homeModules.nix-index
  ]
  ++ fileLib.importModulesRecursive ../../modules/home;
in
{
  inherit hmSharedModules;
  inherit
    mkExtraInputPatches
    mkInputPatches
    mkInputPatchList
    mkPatchedFlake
    mkPatchedInputs
    mkPatchedSource
    ;
  /**
    Create an extended library with the flake's overlay.

    # Inputs

    `flake`

    : 1\. Function argument

    `nixpkgs`

    : 2\. Function argument
  */
  mkExtendedLib = flake: nixpkgs: nixpkgs.lib.extend flake.lib.overlay;

  /**
    Create a nixpkgs configuration with overlays and unfree packages enabled.

    # Inputs

    `flake`

    : 1\. Function argument
  */
  inherit mkNixpkgsConfig;

  /**
    Get home configurations matching a specific system and hostname.

    # Inputs

    `flake`

    : Flake instance

    `system`

    : System architecture

    `hostname`

    : Host name
  */
  mkHomeConfigs =
    {
      flake,
      system,
      hostname,
    }:
    let
      inherit (flake.lib.file) parseHomeConfigurations;
      homesPath = ../../homes;
      allHomes = parseHomeConfigurations homesPath;
    in
    filterAttrs (
      _name: homeConfig: homeConfig.system == system && homeConfig.hostname == hostname
    ) allHomes;

  /**
    Create a Home Manager configuration for a system.

    # Inputs

    `extendedLib`

    : Extended library

    `inputs`

    : Flake inputs

    `system`

    : System architecture

    `matchingHomes`

    : Matching home configurations

    `isNixOS`

    : Whether the system is NixOS
  */
  mkHomeManagerConfig =
    {
      extendedLib,
      inputs,
      system,
      hostname,
      matchingHomes,
      sharedHomeModules ? null,
      isNixOS ? true,
    }:
    if matchingHomes != { } then
      let
        hmSharedModulesResolved = if sharedHomeModules == null then hmSharedModules else sharedHomeModules;
      in
      {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          extraSpecialArgs = {
            inherit inputs system hostname;
            inherit (inputs) self;
            lib = extendedLib;
            flake-parts-lib = inputs.flake-parts.lib;
          };
          sharedModules = hmSharedModulesResolved;
          users = mapAttrs' (_name: homeConfig: {
            name = homeConfig.username;
            value = {
              imports = [ homeConfig.path ];
              home = {
                inherit (homeConfig) username;
                homeDirectory = inputs.nixpkgs.lib.mkDefault (
                  if isNixOS then "/home/${homeConfig.username}" else "/Users/${homeConfig.username}"
                );
              };
            }
            // (
              if isNixOS then
                {
                  _module.args.username = homeConfig.username;
                }
              else
                { }
            );
          }) matchingHomes;
        };
      }
    else
      { };

  /**
    Create special arguments for system configurations.

    # Inputs

    `inputs`

    : Flake inputs

    `hostname`

    : Host name

    `username`

    : User name

    `extendedLib`

    : Extended library
  */
  mkSpecialArgs =
    {
      inputs,
      hostname,
      username,
      extendedLib,
    }:
    {
      inherit inputs hostname username;
      inherit (inputs) self;
      lib = extendedLib;
      flake-parts-lib = inputs.flake-parts.lib;
      format = "system";
    };
}
