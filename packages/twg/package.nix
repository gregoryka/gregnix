{
  lib,
  stdenv,
  fetchurl,
  installShellFiles,
  versionCheckHook,
  inputs,
  ...
}:
# Atlassian's Teamwork Graph CLI
let
  version = "1.4.8";

  # From SHA256SUMS-v${version}, published next to the binaries.
  releaseAssets = {
    aarch64-darwin = {
      platform = "darwin-arm64";
      sha256 = "5e0718e30af443e6c690670bc095519833f5757e9b6963d43d4d57c4f376fe35";
    };
    x86_64-darwin = {
      platform = "darwin-x64";
      sha256 = "7499ef096718cb41b797c917d26030f07d359101d512cf51bad3d4f65cd03c0e";
    };
    aarch64-linux = {
      platform = "linux-arm64";
      sha256 = "b18d8162c55768d4056434a549b3720ca3c65f9d0597a1bc38749864dc0137b0";
    };
    x86_64-linux = {
      platform = "linux-x64";
      sha256 = "a548fbe46f93dd8ff9038a416b606b1b56e13dbdffbdfc1b283ce0a81c413810";
    };
  };

  release =
    releaseAssets.${stdenv.hostPlatform.system}
      or (throw "twg: unsupported system ${stdenv.hostPlatform.system}");

  llmAgents = inputs.llm-agents.packages.${stdenv.buildPlatform.system};
in
stdenv.mkDerivation {
  pname = "twg";
  inherit version;

  src = fetchurl {
    url = "https://teamwork-graph.atlassian.com/cli/twg-${release.platform}-v${version}";
    inherit (release) sha256;
  };

  dontUnpack = true;

  nativeBuildInputs = [
    installShellFiles
  ]
  ++ lib.optional stdenv.hostPlatform.isLinux llmAgents.wrapBuddy;

  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm0755 "$src" "$out/bin/twg"
    runHook postInstall
  '';

  env.DO_NOT_TRACK = "1";

  # After wrapBuddy's postFixup hook, which makes the binary runnable on Linux.
  preFixup = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installTwgCompletions() {
      export HOME="$(mktemp -d)"
      installShellCompletion --cmd twg \
        --bash <($out/bin/twg completion script bash) \
        --fish <($out/bin/twg completion script fish) \
        --zsh <($out/bin/twg completion script zsh)
    }
    postFixupHooks+=(installTwgCompletions)
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
  ]
  ++ lib.optional stdenv.hostPlatform.isDarwin llmAgents.codesignCheckHook;
  codesignTeamId = "UPXU4CQZ5P";
  versionCheckKeepEnvironment = [
    "HOME"
    "DO_NOT_TRACK"
  ];
  preVersionCheck = ''
    export HOME="$(mktemp -d)"
  '';

  meta = {
    description = "Atlassian's Teamwork Graph CLI for Jira, Confluence and other Atlassian apps";
    homepage = "https://developer.atlassian.com/cloud/twg-cli/";
    license = lib.licenses.unfree;
    mainProgram = "twg";
    platforms = lib.attrNames releaseAssets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
