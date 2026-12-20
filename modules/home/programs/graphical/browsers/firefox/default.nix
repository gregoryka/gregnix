{
  config,
  lib,
  pkgs,
  osConfig ? { },

  ...
}:
let
  cfg = config.gregnix.programs.graphical.browsers.firefox;

  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  nvidia = osConfig.gregnix.hardware.gpu.nvidia or { };
  hasNvidia = nvidia.enable or false;
  # AV1 decode arrived with Ampere.
  nvidiaDecodesAv1 =
    !lib.elem (nvidia.architecture or null) [
      "maxwell"
      "pascal"
      "volta"
      "turing"
    ];

  # nvidia-vaapi-driver needs CUDA/NVDEC access to /dev/nvidia* and ioctls
  # that Firefox's RDD sandbox blocks. Wrapping Firefox ensures it applies
  # regardless of how Firefox is launched (e.g., via systemd/vicinae).
  firefoxPackage =
    if hasNvidia then
      pkgs.firefox.overrideAttrs (old: {
        makeWrapperArgs = (old.makeWrapperArgs or [ ]) ++ [
          "--set-default"
          "MOZ_DISABLE_RDD_SANDBOX"
          "1"
        ];
      })
    else
      pkgs.firefox;

  # Defaults, still changeable in about:config.
  pref = value: {
    Value = value;
    Status = "default";
  };

  # Installed and kept up to date from addons.mozilla.org by policy.
  amo = slug: {
    installation_mode = "normal_installed";
    install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
  };
in
{
  options.gregnix.programs.graphical.browsers.firefox = {
    enable = lib.mkEnableOption "Firefox, as the default browser on Linux";
  };

  config = lib.mkIf cfg.enable {
    programs.firefox = {
      enable = true;
      package = if isLinux then firefoxPackage else null;

      # See: https://mozilla.github.io/policy-templates/
      policies = {
        DisableTelemetry = true;
        DisableFirefoxStudies = true;
        DisablePocket = true;
        DontCheckDefaultBrowser = true;
        # 1Password handles passwords.
        PasswordManagerEnabled = false;
        OfferToSaveLogins = false;
        UserMessaging = {
          ExtensionRecommendations = false;
          SkipOnboarding = true;
        };
        # Firefox Sync brings the other extensions; 1Password comes first so
        # it can fill the Firefox account password.
        ExtensionSettings."{d634138d-c276-4fc8-924b-40a0ea21d284}" = amo "1password-x-password-manager";

        # Settings Firefox Sync doesn't carry.
        DNSOverHTTPS = {
          Enabled = true;
          ProviderURL = "https://mozilla.cloudflare-dns.com/dns-query";
          Fallback = true;
        };
        NetworkPrediction = false;
        HttpsOnlyMode = "enabled";
        PromptForDownloadLocation = true;
        Homepage.StartPage = "previous-session";
        DisplayBookmarksToolbar = "always";
        Permissions.Autoplay.Default = "block-audio-video";
        EncryptedMediaExtensions.Enabled = true;
        SearchEngines.Default = "DuckDuckGo";

        Preferences = {
          "browser.download.always_ask_before_handling_new_types" = pref true;
          "general.autoScroll" = pref true;
          "extensions.formautofill.creditCards.enabled" = pref false;
        }
        // lib.optionalAttrs isLinux {
          "widget.use-xdg-desktop-portal.file-picker" = pref 1;
        }
        # NVDEC through nvidia-vaapi-driver (installed by the NixOS NVIDIA
        # module). Firefox blocklists hardware decoding on NVIDIA under Linux,
        # so it's forced on. Without AV1 decode, AV1 is off so sites send
        # VP9/H.264 instead of AV1 decoded in software.
        // lib.optionalAttrs hasNvidia {
          "media.hardware-video-decoding.force-enabled" = pref true;
        }
        // lib.optionalAttrs (hasNvidia && !nvidiaDecodesAv1) {
          "media.av1.enabled" = pref false;
        };
      };
    };

    xdg.mimeApps = lib.mkIf isLinux {
      enable = true;
      defaultApplications = lib.genAttrs [
        "text/html"
        "application/xhtml+xml"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
        "x-scheme-handler/about"
        "x-scheme-handler/unknown"
      ] (_: "firefox.desktop");
    };
  };
}
