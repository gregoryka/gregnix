{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  jq,
  python3,
  ...
}:
let
  version = "2.5.3";
  skillName = "qodo-agent-session-review";
in
# Opt-in skill, not in the CLI-managed bundle `qodo-cli-skills` decodes;
# upstream installs it with `qodo skills install`, which needs `qodo login`
# and writes over the Nix-managed skill directories. The launcher and
# runtime are stdlib Python and never write under the skill directory.
stdenvNoCC.mkDerivation {
  pname = skillName;
  inherit version;

  # Tags aren't signed, so pin the tag's commit.
  src = fetchFromGitHub {
    owner = "qodo-ai";
    repo = "qodo-skills";
    rev = "4784208062947e917d3e39485efe9806f68cb0ac";
    hash = "sha256-CaQEhNbGBE7Z3xCWhZ9A+ec1W8iFNgcuIIoWOzbWvp4=";
  };

  nativeBuildInputs = [ jq ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    catalogVersion="$(jq -r .package.version distribution/catalog.json)"
    if [ "$catalogVersion" != "$version" ]; then
      echo "${skillName}: src is $catalogVersion, expected $version" >&2
      exit 1
    fi

    skill="skills/${skillName}"
    for f in SKILL.md scripts/launch.py runtime/cockpit/__main__.py; do
      [ -f "$skill/$f" ] || { echo "${skillName}: $f is gone from the snapshot" >&2; exit 1; }
    done

    cp -r "$skill" "$out"
    chmod -R u+w "$out"

    # The skill runs the launcher with whatever `python3` is on PATH.
    for f in SKILL.md references/hosts.md; do
      substituteInPlace "$out/$f" \
        --replace-fail 'python3 -B "<skill>/scripts/launch.py"' \
          '${lib.getExe python3} -B "<skill>/scripts/launch.py"'
    done

    runHook postInstall
  '';

  passthru = { inherit skillName; };

  meta = {
    description = "Qodo's Agent Session Review skill: an interactive local browser review of related pull requests";
    homepage = "https://github.com/qodo-ai/qodo-skills/tree/main/skills/qodo-agent-session-review";
    # MIT instructions and launcher; the bundled runtime/ is proprietary
    # Qodo software under Qodo's terms (runtime/LICENSE, NOTICE).
    license = lib.licenses.unfree;
    platforms = lib.platforms.all;
  };
}
