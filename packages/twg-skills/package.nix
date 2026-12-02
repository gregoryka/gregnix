{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  ...
}:
let
  # Not `twg-setup`: it has agents install and upgrade twg outside Nix.
  skillNames = [
    "twg"
    "twg-jira"
    "twg-confluence"
    "twg-status-rollups"
    "twg-agentic-search"
  ];
in
stdenvNoCC.mkDerivation {
  pname = "twg-skills";
  version = "0-unstable-2026-11-26";

  src = fetchFromGitHub {
    owner = "atlassian";
    repo = "twg-cli";
    rev = "1776e13ecabe7d9e35c9e44a0cfc073abd650256";
    hash = "sha256-bXkLkMxs/GvWJruXHb2R71OlIH6t5drQS5Z8NY6Azds=";
  };

  expectedSkillNames = lib.concatStringsSep " " skillNames;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    for skill in $expectedSkillNames; do
      if [ ! -f "skills/$skill/SKILL.md" ]; then
        echo "twg-skills: skills/$skill is gone from the snapshot; update \`skillNames\`" >&2
        exit 1
      fi
      cp -r "skills/$skill" "$out/"
    done

    runHook postInstall
  '';

  passthru = { inherit skillNames; };

  meta = {
    description = "Atlassian's Teamwork Graph CLI agent skills for Jira and Confluence";
    homepage = "https://github.com/atlassian/twg-cli/tree/main/skills";
    license = lib.licenses.unfree;
  };
}
