{
  config,
  lib,

  ...
}:
let
  inherit (lib) types;
  inherit (lib.gregnix) mkOpt;

  cfg = config.gregnix.services.nut;

  # upsd and upsmon only talk over localhost, so the password is a random
  # per-machine value instead of a secret in this repo.
  passwordFile = "/var/lib/nut/upsmon.password";
in
{
  options.gregnix.services.nut = {
    enable = lib.mkEnableOption "a USB UPS with Network UPS Tools (standalone)";
    name = mkOpt types.str "myups" "The UPS name in ups.conf.";
    driver = mkOpt types.str "usbhid-ups" "The NUT driver for the UPS.";
  };

  config = lib.mkIf cfg.enable {
    power.ups = {
      enable = true;
      mode = "standalone";

      ups.${cfg.name} = {
        inherit (cfg) driver;
        port = "auto";
      };

      users.upsmon = {
        inherit passwordFile;
        upsmon = "primary";
      };

      upsmon.monitor.${cfg.name} = {
        system = "${cfg.name}@localhost";
        user = "upsmon";
        type = "primary";
      };
    };

    systemd.services.nut-password = {
      description = "Generate the local upsmon password";
      before = [
        "upsd.service"
        "upsmon.service"
      ];
      requiredBy = [
        "upsd.service"
        "upsmon.service"
      ];
      unitConfig.ConditionPathExists = "!${passwordFile}";
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
      };
      script = ''
        mkdir -p "$(dirname ${passwordFile})"
        tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 >${passwordFile}
      '';
    };
  };
}
