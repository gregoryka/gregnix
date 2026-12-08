{
  lib,
  stdenv,
  writeShellApplication,
  coreutils,
  oo7,
  ...
}:
let
  # The Keychain's service, and the Secret Service attribute, every item is
  # stored under; the secret's name is the account, or the attribute's value.
  namespace = "gregnix-secret";

  # `security -i` reads the command from stdin, so the secret stays out of
  # argv; hex-encoded (`-X`), it needs no quoting there. The item's ACL
  # trusts its creator, /usr/bin/security, so `get` reads it without a
  # prompt. 44 is security's exit status for a missing item.
  darwinBackend = ''
    security=/usr/bin/security

    backend_get() {
      "$security" find-generic-password -s ${namespace} -a "$name" -w 2>/dev/null
    }

    backend_set() {
      local hex
      hex=$(printf %s "$1" | od -An -v -tx1 | tr -d ' \n')
      printf 'add-generic-password -U -s %s -a %s -l %s -X %s\n' \
        ${namespace} "$name" "${namespace}:$name" "$hex" | "$security" -i >/dev/null
    }

    backend_delete() {
      "$security" delete-generic-password -s ${namespace} -a "$name" >/dev/null 2>&1 || [[ $? -eq 44 ]]
    }
  '';

  # The default collection (`login`). `store` replaces an item with the
  # same attributes, and `lookup` prints nothing, successfully, when none
  # matches.
  linuxBackend = ''
    backend_get() {
      oo7-cli lookup --secret-only "${namespace}=$name"
    }

    backend_set() {
      printf %s "$1" | oo7-cli store "${namespace}:$name" "${namespace}=$name"
    }

    backend_delete() {
      oo7-cli delete "${namespace}=$name"
    }
  '';
in
writeShellApplication {
  name = "gregnix-secret";
  runtimeInputs = [ coreutils ] ++ lib.optionals stdenv.hostPlatform.isLinux [ oo7 ];
  text = ''
    die() {
      echo "gregnix-secret: $*" >&2
      exit 1
    }

    usage() {
      cat >&2 <<'EOF'
    Usage: gregnix-secret get <name>
           gregnix-secret set <name>     (secret on stdin, or prompted for)
           gregnix-secret delete <name>
    EOF
      exit 2
    }

    ${if stdenv.hostPlatform.isDarwin then darwinBackend else linuxBackend}

    [[ $# -eq 2 ]] || usage
    name=$2
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid name '$name'"

    case $1 in
      get)
        secret=$(backend_get) && [[ -n $secret ]] ||
          die "no secret named '$name'; store one with: gregnix-secret set $name"
        printf '%s\n' "$secret"
        ;;
      set)
        if [[ -t 0 ]]; then
          IFS= read -rsp "Secret for $name: " secret
          echo >&2
        else
          secret=$(cat)
        fi
        [[ -n $secret ]] || die "empty secret"
        backend_set "$secret"
        ;;
      delete) backend_delete ;;
      *) usage ;;
    esac
  '';

  meta = {
    description = "Get, set and delete named secrets in the platform secret store (the Keychain on Darwin, the Secret Service on Linux)";
    mainProgram = "gregnix-secret";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
}
