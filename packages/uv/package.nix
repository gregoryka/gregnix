{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  versionCheckHook,
  pkgs,
  inputs,
  github-attestation-check-hook,
  ...
}:
# Darwin: signed upstream release, for Keychain binding (see ARCHITECTURE.md).
let
  inherit (pkgs) uv;

  version = "0.13.13";
  repo = "astral-sh/uv";
  commit = "f213d1e48907decaf429002021f5f8a0c282c074";

  releaseAssets = {
    aarch64-darwin = {
      triple = "aarch64-apple-darwin";
      sha256 = "9e859ab62a9ad9a37ad8f33bb6982fd1529f1d6cd166355b77eb30fec703a5e5";
    };
    x86_64-darwin = {
      triple = "x86_64-apple-darwin";
      sha256 = "3d03adbdd9f943190a6cc21042396d084f5389a2f2fdeea947616ed8f39d90f5";
    };
  };

  release = releaseAssets.${stdenvNoCC.hostPlatform.system};

  darwinRelease = stdenvNoCC.mkDerivation {
    pname = "uv";
    inherit version;

    src = fetchurl {
      url = "https://github.com/${repo}/releases/download/${version}/uv-${release.triple}.tar.gz";
      inherit (release) sha256;
    };

    sourceRoot = "uv-${release.triple}";

    nativeBuildInputs = [
      installShellFiles
      github-attestation-check-hook
    ];

    githubAttestations = github-attestation-check-hook.fetchAttestations {
      inherit repo;
      inherit (release) sha256;
      hash = "sha256-nuO+/BfogudUqp9EdAnnPp2EgYE0DT35vpXUL7hNNTs=";
    };
    githubAttestationRepo = repo;
    githubAttestationWorkflow = ".github/workflows/release.yml";
    githubAttestationSourceRef = "refs/heads/main";
    githubAttestationTag = version;
    githubAttestationCommit = commit;

    dontFixup = true;

    installPhase = ''
      runHook preInstall
      install -Dm0755 uv "$out/bin/uv"
      install -Dm0755 uvx "$out/bin/uvx"
      installShellCompletion --cmd uv \
        --bash <($out/bin/uv generate-shell-completion bash) \
        --fish <($out/bin/uv generate-shell-completion fish) \
        --zsh <($out/bin/uv generate-shell-completion zsh)
      runHook postInstall
    '';

    doInstallCheck = true;
    nativeInstallCheckInputs = [
      versionCheckHook
      inputs.llm-agents.packages.${stdenvNoCC.hostPlatform.system}.codesignCheckHook
    ];
    codesignTeamId = "2DC432GLL2";

    meta = uv.meta // {
      changelog = "https://github.com/${repo}/blob/${version}/CHANGELOG.md";
      platforms = lib.attrNames releaseAssets;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  };
in
if stdenvNoCC.hostPlatform.isDarwin then darwinRelease else uv
