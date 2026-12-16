{
  lib,
  stdenv,
  fetchurl,
  versionCheckHook,
  pkgs,
  inputs,
  pgp-check-hook,
  ...
}:
# nixpkgs' sonarqube-cli, plus checks of the vendor binary against
# SonarSource's detached PGP signature and, on macOS, its Developer ID
# signature. Referenced through `pkgs` because `sonarqube-cli` here resolves
# to this package itself.
let
  inherit (pkgs) sonarqube-cli;

  # Signatures for the nixpkgs version below; bump them together.
  version = "1.14.0.18819";
  signatureHashes = {
    x86_64-linux = "sha256-dSbCAwsLkKp/P1cfswXuK3wYPe9xrCaGBOUfN0KbpIQ=";
    aarch64-linux = "sha256-eiYzUjFyrO1PGUnI1pZt+TiQ0LZJVmkeqOcKF45EpVA=";
    aarch64-darwin = "sha256-KR0yLsG0NNg45fipIqv1Aag/TUMsuw82oAP2VsrGn5g=";
  };
in
assert lib.assertMsg (sonarqube-cli.version == version)
  "gregnix sonarqube-cli: nixpkgs now ships ${sonarqube-cli.version}; update the pinned signature hashes for it (pinned: ${version})";
sonarqube-cli.overrideAttrs (old: {
  pgpSignature = fetchurl {
    url = "${old.src.url}.asc";
    hash = signatureHashes.${stdenv.hostPlatform.system};
  };
  inherit (pgp-check-hook.keys.sonarsource) pgpKey pgpFingerprint;
  codesignTeamId = "4ZTCVDL4KL";

  nativeBuildInputs = old.nativeBuildInputs or [ ] ++ [ pgp-check-hook ];
  nativeInstallCheckInputs =
    old.nativeInstallCheckInputs or [ ]
    ++ [ versionCheckHook ]
    ++
      lib.optional stdenv.hostPlatform.isDarwin
        inputs.llm-agents.packages.${stdenv.hostPlatform.system}.codesignCheckHook;
  # `sonar --version` prints only major.minor.patch, and writes logs under
  # $HOME.
  versionCheckKeepEnvironment = [ "HOME" ];
  preVersionCheck = ''
    export HOME="$(mktemp -d)"
    version=${lib.versions.pad 3 version}
  '';
})
