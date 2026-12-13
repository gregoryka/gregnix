{
  config,
  lib,
  pkgs,

  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.programs.graphical.apps.ssh-askpass;

  fuzzelAskPass = pkgs.writeShellApplication {
    name = "fuzzel-ssh-askpass";
    runtimeInputs = [ pkgs.fuzzel ];
    text = ''
      prompt="''${1:-Enter passphrase:}"
      if [ "''${SSH_ASKPASS_PROMPT:-}" = "confirm" ]; then
        choice="$(printf 'Yes\nNo\n' | fuzzel --dmenu --lines=2 --only-match --cache=/dev/null --layer=overlay --namespace=${lib.escapeShellArg cfg.namespace} --mesg="$prompt" --prompt="> ")"
        [ "$choice" = "Yes" ]
      else
        exec fuzzel --dmenu --password --cache=/dev/null --layer=overlay --namespace=${lib.escapeShellArg cfg.namespace} --mesg="$prompt" --prompt-only="> "
      fi
    '';
  };
in
{
  options.gregnix.programs.graphical.apps.ssh-askpass = {
    enable = mkEnableOption "a Wayland SSH_ASKPASS prompt backed by fuzzel";

    namespace = mkOpt types.str "ssh-askpass" ''
      Wayland layer-shell namespace passed to `fuzzel` (`--namespace`), so
      compositor layer rules (e.g. screencast blocking) can target the prompt
      separately from normal launchers.
    '';

    program = mkOption {
      type = types.str;
      readOnly = true;
      default = lib.getExe fuzzelAskPass;
      description = "Path to the generated `fuzzel-ssh-askpass` executable.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "gregnix.programs.graphical.apps.ssh-askpass is only supported on Linux.";
      }
    ];

    home.sessionVariables.SSH_ASKPASS = cfg.program;
    systemd.user.sessionVariables.SSH_ASKPASS = cfg.program;
  };
}
