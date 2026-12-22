{
  lib,
  makeSetupHook,
  cosign,
  gh,
  jq,
  ...
}:
# Add to nativeBuildInputs with githubAttestations (a vendored
# `gh attestation download` file) and the githubAttestation* policy
# attributes the script documents set.
makeSetupHook {
  name = "github-attestation-check-hook";
  propagatedBuildInputs = [
    cosign
    gh
    jq
  ];
  substitutions = {
    # Sigstore public-good and GitHub trusted roots, from
    # `gh attestation trusted-root` (which verifies them through TUF).
    # Regenerate when a release is signed by keys this copy predates.
    trustedRoot = ./trusted_root.jsonl;
  };
  meta = {
    description = "Setup hook that verifies GitHub build provenance and release attestations offline";
    platforms = lib.platforms.all;
  };
} ./github-attestation-check.sh
