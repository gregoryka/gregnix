{ config, ... }:
{
  gregnix = {
    archetypes.personal.enable = true;
    suites.common.enable = true;

    nix.useLix = true;

    user = {
      enable = true;
      name = "gregory.kanter";
    };

    programs = {
      terminal = {
        emulators = {
          kitty.enable = true;
          ghostty.enable = true;
        };
        tools = {
          antigravity-cli.enable = true;
          git = {
            signingAgent = config.gregnix.services.ssh-tpm-agent.socket;
            identities.github-personal.signingKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBM+Wzo4Q4B1a5bpGYCZShfoR1WTdVqQhs1uyRlSTaf+vJB64ZtFjK6Mn/8CyusqIBGGIDF8+dWO/NLxYTTmABIk=";
          };
          ssh.hosts."github.com" = {
            user = "git";
            identityAgent = config.gregnix.services.ssh-tpm-agent.socket;
            publicKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBDRA5omrIOAeSNl1D/rsQxnOW+9OFBJpWYiXPCYJKIS56rTuSwJPPpfxwtyVDzm2cZ1MltHXfd4sCyaXOLs+2r4=";
            identitiesOnly = true;
            hostKeys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
              "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg="
              "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk="
            ];
          };
        };
      };

      graphical = {
        browsers.firefox.enable = true;

        apps = {
          antigravity-hub.enable = true;
          dolphin.enable = true;
          jellyfin-desktop.enable = true;
          ssh-askpass.enable = true;
          vicinae = {
            enable = true;
            settings.telemetry.system_info = false;
          };
          vscode.enable = true;
        };

        wms.hyprland = {
          enable = true;
          fileManager = "dolphin";
          # GTX 1080 renders; the iGPU drives nothing. Symlinks from the
          # host's udev rules.
          drmDevices = [
            "/dev/dri/dgpu"
            "/dev/dri/igpu"
          ];
          monitors = [
            {
              output = "DP-4";
              mode = "2560x1440@100";
              position = "0x0";
              scale = "1";
            }
            {
              output = "DP-2";
              mode = "2560x1440@100";
              position = "2560x0";
              scale = "1";
            }
            {
              output = "";
              mode = "preferred";
              position = "auto";
              scale = "1";
            }
          ];
        };
      };
    };

    services.ssh-tpm-agent = {
      enable = true;
      askPass = config.gregnix.programs.graphical.apps.ssh-askpass.program;
    };
  };

  home.file.Storage.source = config.lib.file.mkOutOfStoreSymlink "/data";

  home.stateVersion = "26.11";
}
