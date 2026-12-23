{
  config,
  lib,
  pkgs,
  osConfig ? { },

  ...
}:
let
  inherit (config.gregnix.programs.terminal.tools.ssh) secretiveSocket;

  inherit (pkgs.gregnix.git-ssh-keygen-secretive) secretiveForwardedSocket;
in
{
  gregnix = {
    archetypes.work.enable = true;
    archetypes.personal.enable = true;
    suites.common.enable = true;

    nix.useLix = true;

    user = {
      enable = true;
      name = "gregory.kanter";
    };

    programs.terminal = {
      emulators.kitty.enable = true;
      emulators.ghostty.enable = true;
      tools = {
        gh = {
          tokenSopsFile = lib.getFile "secrets/work/gregory-m4-pro-mac/gh.yaml";
          tokenSopsKey = "gh_personal_token";
          enterpriseTokenSopsFile = lib.getFile "secrets/work/gregory-m4-pro-mac/gh.yaml";
        };
        git = {
          identities.github-personal.signingKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBDI5PsLlWLx4LzYWXtSXkzaYuiwfjcStFwVxIJD708P0caNDLZU/J1C0LuSLwV9m2AaC19dCPvnUjmULsrrwDSA=";
        };
        podman.enable = true;
        qodo.tokenSopsFile = lib.getFile "secrets/work/gregory-m4-pro-mac/qodo.yaml";
        ssh = {
          hosts = {
            "dev-vm" = {
              hostName = config.sops.placeholder.dev_vm_ip;
              user = "user";
              identityAgent = secretiveSocket;
              publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBJFdl9FOAgLXOpRupIEvaowKVQjG4ScYK7v2j+lW19RILGHamIhnsNQP0CRhWG5lKrcYV4KjQ4ezjQ9a+rcnTok=";
              remoteForwards = [
                {
                  local = secretiveSocket;
                  remote = secretiveForwardedSocket;
                }
              ];
              hostKeys = [
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILDnMt0VZYFyjEgXGpErGwT0VSJ4wZ90tbmW9IVaUxKQ"
                "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBJ+RpOd+liw8YFTykUvsu2dw8/jcFQjzzaPa2UfqXcu2Jl5J1UiUCQJefDjbXMJYje6m8yCJTTYtmH/kndhmab0="
                "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC5QKChzryXeGNMtNO8G7BS3DqJnHiRVu61X9tpEsYYrxRu+nRJSrlUak/vzD1DGSACkO5xLCvo19robrIDApFEw/ADFRxNTGTNXLZVH1AIw5uaoA7koa96SalE836nwxB/UeNSoFUwUxam4KeQuuIu/nhgaKfwGxxaiGBx+xK9aiwLKnLPf805A+efj9QuShQJAGql6/F7mvJBlT6FT0lCnm36qbTxDhpsK5zSaCIk7nIvz2Qo8kuyqesXKZTth9Hu571IjZbPV3DkK/7hwhWCdzeh1QQZIoyxuUfR0S9YpK5lSp88EwKGfbR14EzuMXc8kreCv8Z44tOh+Rd79rgop+rBxKZc0B1iKrpmnaL62qTWyM12m3GQDn3tWyxZw9dfke+31DJIgaug+VYmYusZJm/aIVis0+PWhXb2I+EFO6h61fhEbi18nEkX3Bmkh8gXk9lQaK4hBi5VTRl6v6EPLQwdF4paA1voNBWAIMNRO3BJXmPt4TOjNhr/sviw2a8="
              ];
            };

            "gregory-desktop" = {
              hostName = "gregory-desktop.local";
              user = "gregory.kanter";
              identityAgent = secretiveSocket;
              publicKey = "ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBF6CFTchqSE3pCwo+MEOFfr8nZSrUxgIIqo1WzuSIunhNgXVqcBrTMRgZ0KFeaCI83iCE/JaVPUhsH1KLKBI3TVqW/Qzbh6MJocKpI5ceogzZ2BM57crYRQ4wm+YWJ41sA==";
              identitiesOnly = true;
              hostKeys = [
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILuz3RkB5UHQ2lk2xzDl/WsQwguMcGWvYdPEOuQ1h0Wl"
                "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVALQsS+euJeDU2mn1JTx3O7Tgn/63CxVXYP6+j+Jv9jv4U2G0ZvpsGYnVP7IgQRAO9RpMQgqEQP2dJ2jsstrNDP52rL4A2gGr12W3R9oJtocFEaqQx1keRzXXTNWFZ4IemSUyIDNFu2+klZrYbuuT6xk6wzeC/QQCnZEZm2P1Lf0EVhPgWCHI3dTRTQe2EsxwFUhNW5y/7/hps6rwqRwWWbqijgYena4Py87Ky857HrQwQGFM1HNfuelY6yJyFoba50WAw3iuVKWQ7VDZGtTUsP/A/TZkgYk50sb0ShsJ2WmlZW4uyyziIzOgyG5xK0sCnFqF5SvmBzqIsQfCMvBYlraHBGe3bK2C9dLCxlLiizUdUABM3KCcyU178XuxBhUAJFzaipAjg37njIkEk3hfLGh1RjznBg4nUcNZUZOiTcRa1Jm5k3+ealG3ceHCDBE0uJ6gBg/lAQe3ketW4iGQaTf7bmaeTxaYVbF+wgbGqiGvZPhYXUgPAAWoOsdv3TpRI/1NLOrdfT9/Lse09ZQACYL1PRiMVmQ8JADvtAVsJ+OSBzhCPPoCXNg9S5e2QR6Y8T/gr0z9sSRBAMZgUtcH0ne4+lEIPbdtiYrrfN7xtmPakS+8FvNxZydKcV6cBmkgftDHXSh5KvEArEP+HiHCuissFVXmPOheKbGEEqreTq0+gipJq7Y9ciVHtbAwbCMmbDpNwpSogLveie7NMOC2UlmaYs0AhRLFnM5hHHpmfO7KZa7BMPTMx2ii2/PrWwJOnc4wGA+VuJ8xDJ4U3ScvPEfss0xj7rcyCZ25VSwpeB0Ugnr29dXbOw0O3UKe4aqm57QZjQMbctajvSBnV0TC9PFAR0qqYvT4/YTIdmwhoy58dYFoq3bbN0ybyKmLawA1bTMGzLrpnZTmftIsyXK76pIqbGcen4AxC0sZBb++QH/ZcsrNmf1e9IFtMpAp3oB9c0I799QHGv7IOQA+alzKXvPgEx4OhnP49KzJlueII8DFIS1iWFPcnV9YtS+FAP3l8Of7tTx7s265U6LaR3NStF5COoD7/2peXAZN52eOXn0OwB1E1WLwox11TIlSSbIgxJESWAXvnqA3K/xLCmEjA3UZjeVXOogjmEO7g1uoIyojFa6jFighRUZ+JfzvoApuJGspamD6x2cSCvAK2sc/r5dsa9nNac6/CjLAppGR2zVoW/vaCuHSElPrsgdOmg89S8zTbNkIDrIQxDUiVgvCoU2BPyElj5LAmgdEXeFWFHmhkCHLpGd8vhJjOvnBY64OL16FdZEdDWk+k34GVzYRYeeEkzxyjfqX0nIsmuup0eM6h1SZDsQSEqrmwdNKihXX36O83riltZEB2/DWslfcOCGw4knLAA/8AJYaYiDs95roMX2kIwjLZ8pLXeZdrdlRpan2/GAYmg5DY+Wy/SAb2CvNeHP1ABBvuGCcRtyHvY7lSEUotcieq806Gnk+nvlmwO+ON/ou694gplsVqNjcrxe1FMS4qwHc7Z3IiJB7Z5H1BzEUWyqV0+TemNs5AIamDyKf/yg6u4E0mNLI7fCDKWB4i1cMCmBdj3/SyEJzwaLGcn5+jG6DrIZPI8SxhiAKWXM1UvFHItC3XiMphJSHPoBQ7wGZcyTBeBQX9kMk552gQg0poia7of8O6IpIQPvhu+u/sWEKL+wh8kkEB+tkKKrQ3U9dQqjKVHMRD2SqCFwGymf6udypHEhwQsl0l7Z5p3X61h023nDs5TO4KCyU6n1QVVVWak4X7nXc5K4ruV4qnG1VFGUrNfzmq95c/1gQ4"
                "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC1kcMZYDirQKDIrDykMS/4kdmESIh6tFPEGHvpnrt0LBcgWdDL7ZI98VE4oEuid+ci1aPG+LesEe1il0kSMDjfh7qXP3k1Ttx5UyyzeZ0WwtNydAxy+XOBVGITISFJLAp9TSlsWRDdb8EGAy63gLnBGfOsgTrDROU7K3Cs6Ae1hnx76gBHYjvIMBj1WuZ1SrDBw54j4jJ41CifPOZ4/sb4pBhEnDBb2q94fQHpBWnQDQsOWD7074Lv0SdcZVSdyU8VCdC3hOrhig81UkXt410xSaeuLKLn5QpbhL9Ke/yyzX70fQBQhHKst68rltpg4BL2vHHV1pdcmy4xtemwplbp+5GfrViWPf8PMuAnlScoy1if/MWkF4cO0k4r0vsYQDQJ6phxZK/iA/MDAKfYRRUqbpWMDdDmxMIgO5SmGJWbufy2khbjHs/ORb1gwzewO/uAP27izR+OE4yiOE8j003I/HmnsiEEPOJYl5bJoizHUt1vg+OjswL3L+xqJ3Wt8saoIEV7k3B9TKRFBCBR+uEjW5xx1+bANyh0XBiIY9QTd3Qn9gRfNRYP4Kl+GW/IlNI2+NsaCjcH4Kl4HDAI49xt4kq80DLBPQRsvP9ZjZQcnCsNHARJANVn5r8fKt3E0Y2Q6MCXk2TTum6/ilh9ipxh8ciP2ZuPMdauFj5507CiXw=="
              ];
            };

            "github.com" = {
              user = "git";
              identityAgent = secretiveSocket;
              publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBHsAnxFsuKBJ5jAc237HTyHH0eCd/iE+Qi+DBx6kw0CnMdz4xmh3pR9b0xjDIYSVOicwPvFJ30CNl640y/vgA2Q=";
              identitiesOnly = true;
            };

            "github-s1" = {
              user = "git";
              identityAgent = secretiveSocket;
              publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBIFn4LwHejbKrC95+ysTZK3UZ4gSlHsC/cjTY6boWCjlfAc1jcuoW6UX36QpzATPzMqlq0aqjhHSCVcB8Jt/EcA=";
              identitiesOnly = true;
            };

            "ghe" = {
              user = "git";
              identityAgent = secretiveSocket;
              publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBMJ6D2lXvPwSyT4KVjX/S0N2rxYV6K7Ik1uxbVATiBlfdimu//Kg+BxE94pQC/Q7Gx34E9HDKtCshPjjwLO/Xb4=";
              identitiesOnly = true;
            };
          };
        };
      };
    };

    programs.graphical.apps.jetbrains.claude-code-integration.enable = true;

    programs.graphical.apps.vicinae = {
      settings = {
        telemetry.system_info = false;

        providers."@thomaslombart/jira".preferences.siteUrl = "sentinelone.atlassian.net";
        providers."@khasbilegt/1password".preferences.version = "v8";
      };

      secretSettings.providers."@thomaslombart/jira".preferences.email = config.sops.placeholder.email;

      extensions =
        with pkgs.gregnix;
        [
          raycast-github
          raycast-github-for-enterprise
          raycast-jira
          raycast-brew
        ]
        ++ lib.optional (osConfig.gregnix.programs.graphical.apps._1password.enable or false
        ) raycast-1password;
    };
  };

  sops.secrets.dev_vm_ip.sopsFile = lib.getFile "secrets/work/gregory-m4-pro-mac/ssh.yaml";

  home.stateVersion = "26.05";
}
