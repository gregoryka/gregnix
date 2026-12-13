{
  config,
  lib,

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

  cfg = config.gregnix.services.ssh-tpm-agent;
in
{
  options.gregnix.services.ssh-tpm-agent = {
    enable = mkEnableOption "ssh-tpm-agent, an SSH agent backed by TPM2-sealed keys";

    keyDir = mkOpt (types.nullOr types.path) null ''
      Directory containing TPM-sealed keys (defaults to `~/.ssh`).
    '';

    extraArgs = mkOpt (types.listOf types.str) [ ] ''
      Extra arguments passed to `ssh-tpm-agent`.
    '';

    askPass = mkOpt (types.nullOr types.str) null ''
      Path to the `SSH_ASKPASS` executable passed to `ssh-tpm-agent.service`
      for prompting for TPM key PINs.
    '';

    socket = mkOption {
      type = types.str;
      readOnly = true;
      default = "\${XDG_RUNTIME_DIR}/ssh-tpm-agent.sock";
      description = ''
        Path to the socket-activated `ssh-tpm-agent` socket (suitable for
        OpenSSH's `IdentityAgent`, which expands `''${XDG_RUNTIME_DIR}`).
      '';
    };
  };

  config = mkIf cfg.enable {
    services.ssh-tpm-agent = {
      enable = true;
      inherit (cfg) keyDir extraArgs;
    };

    systemd.user.services.ssh-tpm-agent.Service.Environment = mkIf (cfg.askPass != null) (
      lib.mkForce [
        "SSH_TPM_AUTH_SOCK=%t/ssh-tpm-agent.sock"
        "SSH_ASKPASS=${cfg.askPass}"
      ]
    );
  };
}
