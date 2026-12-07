{ lib, ... }:
{
  gregnix = {
    archetypes.work.enable = true;
    suites.common.enable = true;

    nix.useLix = true;

    user = {
      enable = true;
      name = "user";
    };

    programs.terminal = {
      tools = {
        gh = {
          tokenSopsFile = lib.getFile "secrets/work/linux-build24/gh.yaml";
          enterpriseTokenSopsFile = lib.getFile "secrets/work/linux-build24/gh.yaml";
        };
        ssh = {
          authorizedKeys = [
            # Secretive-backed key on the Mac, allowed to log in as this user.
            "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBJFdl9FOAgLXOpRupIEvaowKVQjG4ScYK7v2j+lW19RILGHamIhnsNQP0CRhWG5lKrcYV4KjQ4ezjQ9a+rcnTok="
            # 1Password stored ssh key, for backup access
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPP5CGim0pS4RQLjTrMC8OaI1aO5n7H8Ajuy/mf+F1VX"
          ];
        };
        terminfo.enable = true;

        qodo.tokenSopsFile = lib.getFile "secrets/work/linux-build24/qodo.yaml";
        twg.storageKeySopsFile = lib.getFile "secrets/work/linux-build24/twg.yaml";
      };
    };

    services.oo7 = {
      enable = true;
      passwordSopsFile = lib.getFile "secrets/work/linux-build24/oo7.yaml";
    };

    system.certs.enable = true;
  };

  home.sessionPath = [ "$HOME/.local/bin" ];

  targets.genericLinux = {
    enable = true;
    gpu.enable = false;
  };

  home.stateVersion = "26.05";
}
