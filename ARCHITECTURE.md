# **Multi-Platform Nix Flake Architecture Guideline**

This document outlines a standardized architecture for a multi-platform Nix Flake, integrating NixOS, nix-darwin, and Home Manager with a primary focus on secure secrets management.

# **Secrets Management Strategy**

Secrets management must be categorized by the machine's role, the data's sensitivity, and its lifecycle. We use a tiered approach to balance security and usability.

## **Security Sources**

Wherever possible, prioritize hardware security over software-based management.

- **macOS**: Secure Enclave.  
- **PC/Linux**: TPM, Nitrokey.

## **Categorization & Handling**

### **1\. Privacy Secrets (Reconnaissance Deterrence)**

These secrets include personal data (e.g., email addresses) and infrastructure details (e.g., internal IPs, internal URLs). While they lack inherent security value (access credentials), they provide an attacker with a map of the environment.

- **Handling**: Encrypted in the flake via `sops`, so they never appear in the public repo in plain text. On the machine, prefer rendering them into RAM-backed config files (e.g., via `sops.templates` in `sops-nix`); a tool keeping them in its own config file on disk is acceptable.  
- **Threat Model**: The public repo is what they are protected from. On the machines themselves, reading them requires access to the user's files, which implies a significantly compromised system state.

### **2\. Security Secrets (Access Credentials)**

These include private keys, passwords, and access tokens that grant direct system access. Their protection must minimize disk/RAM exposure.

- **Handling**: Prefer the platform's secret store, through the tool's own login. Otherwise, prefer process injection. Avoid RAM-backed files where possible.

#### **Tools & Enforcement**

- **CLI tools**: The tool's own platform secret store (e.g. `<tool> auth login`) when the tool qualifies (see Platform Secret Stores below). Otherwise, runtime SOPS decryption with Nix managing the wrapper.
- **Daemons**: Linux - Use systemd-creds with LoadCredential.
- **Flatpak apps (Linux)**: Use oo7.

#### **Platform Secret Stores**

A tool's own store keeps its secrets out of Nix, and lets the tool pick the right credential itself (e.g. per server or context), with the same `auth login` flow on every platform.

##### **macOS: Executable-Bound Keychain Storage**

SOPS decryption and `/usr/bin/security`-readable keychain items are available to any process running as the user. A macOS keychain item can instead be bound to a single executable, so other processes get an approval dialog rather than the secret. Prefer the tool's own keychain storage (e.g. `<tool> auth login`) over a SOPS wrapper when the executable meets both requirements:

1. **Calls the Security framework directly.** The item's ACL then trusts the tool itself. Tools that shell out to `/usr/bin/security` (e.g. `gh`) produce items any process can read.
2. **Has a stable code-signing identity.** A Developer ID (or other certificate-anchored) signature yields a designated requirement that survives updates and Nix store path changes. Ad-hoc signed binaries (most Nix-built tools, e.g. `jk`) are bound by cdhash, so every rebuild invalidates the ACL and triggers an approval dialog that blocks agents.

Optional nice-to-haves (not enforced by the Security framework, but they strengthen the binding):

- **Hardened runtime.** Blocks `DYLD_INSERT_LIBRARIES` and debugger attachment, which could otherwise run code inside the trusted process and read the secret.
- **Does not hand the secret out.** No command (e.g. `<tool> auth token`) or debug output that prints the stored credential, no passing it to child processes (e.g. via environment variables), and no unauthenticated configuration (proxies, CA certificates, alternative server URLs) that redirects where it is sent.

The Nix package must also leave the vendor signature intact; verify with `codesign -v --strict` and `codesign -dv` (look for a `TeamIdentifier`, and `flags=0x10000(runtime)` for the hardened runtime). Install such tools unwrapped, since the ACL is checked against the process that reads the item.

This protects the raw secret, not its use: any process can still run the tool.

##### **Linux: Secret Service (oo7)**

Use oo7 as the Secret Service on every Linux host (`services.oo7` on NixOS, `gregnix.services.oo7` elsewhere). Prefer a tool's Secret Service storage over a SOPS wrapper when the tool stores its secrets through the Secret Service API, rather than in a plain-text or file store of its own.

Unlock the keyrings, in order of preference, with:

1. **The login password**, through pam_oo7.
2. **A systemd credential** (`oo7.keyring-encryption-password`) in the user's encrypted credstore, bound to the TPM where there is one (systemd 258 or newer).
3. **A SOPS-held password**, passed in with `LoadCredential`, on hosts with neither (e.g. SSH-key-only hosts on older systemd).

Unlocked keyrings are readable by any process running as the user, so this protects secrets at rest, as a SOPS wrapper does, but not from same-user processes. Linux has no equivalent of the macOS per-executable binding; isolation there requires a separate user or a sandbox.

##### **Tools Without a Store: `gregnix-secret`**

For a credential that a tool only reads from its environment (e.g. `ART_TOKEN` in the s1 devshell), `gregnix-secret get|set|delete <name>` keeps it in the platform store: a generic password in the login Keychain on macOS (service `gregnix-secret`, account `<name>`), and an item in oo7's default (`login`) collection on Linux (attribute `gregnix-secret=<name>`). Prefer it over SOPS for credentials that are per host and expire, so renewing one is a single `gregnix-secret set <name>` on each host, with no commit or rebuild, and no plaintext file on disk. Keep SOPS for credentials needed before login (e.g. by daemons) or shared across hosts.

This does not isolate the secret from same-user processes: the Keychain item is created and read through `/usr/bin/security`, so any process running as the user can read it, as with SOPS or an unlocked oo7 keyring.

##### **Assessed tools**

- `sonar` (sonarqube-cli 1.11): meets both requirements and has the hardened runtime, but does hand the secret out. It passes the token to its MCP container via `SONARQUBE_TOKEN` in the container runtime's environment, and `sonar config set` can change the proxy, CA certificate and `mcp.container.serverUrl` without authentication. Keychain storage still prevents trivially reading the token, but does not stop a determined same-user process from obtaining it. On Linux it keeps its token, and its proxy settings, in the Secret Service (oo7), in the default `login` collection.
- `gh`: fails 1 (uses `/usr/bin/security`); use SOPS.
- `jk` (0.0.45 upstream release binary): meets both requirements and has the hardened runtime (a Nix source build is ad-hoc signed and fails 2, so the package installs the release binary on macOS). It does hand the secret out: `config.yaml` sets the controller URL, proxy, CA certificate and `insecure` without authentication. On Linux it keeps its tokens in the Secret Service (oo7), in a `jk` collection of its own.
- `uv` (0.13.13 upstream release binary, with the `native-auth` preview feature): meets both requirements and has the hardened runtime; nixpkgs' build is ad-hoc signed and fails 2, so the package installs the release binary on macOS. It does hand the secret out: `uv auth token` prints a stored credential, and `uv auth helper` returns it to any caller. On Linux it keeps its credentials in the Secret Service (oo7), in the default `login` collection.
- `twg` (Teamwork Graph CLI 1.4.8 release binary): its default store is plain-text JSON under `~/.config/twg`, so the twg module selects its encrypted store (`TWG_SECRET_STORE=keychain`, still marked experimental), which keeps the OAuth tokens in an encrypted database. On macOS, the database's root key is a Keychain item, and twg meets both requirements: a native addon calls the Security framework directly, and the binary is Developer ID signed, hardened-runtime and notarized, with a designated requirement of its identifier and team. It does hand the secret out: `twg env --export` prints the session's access token, `twg env --exec` passes it to a child process, and environment variables such as `TWG_ENDPOINT` and `TWG_CUSTOM_HEADERS` change where requests go without authentication. On Linux, a wrapper supplies the root key in `TWG_AUTH_STORAGE_KEY`, decrypted from SOPS.

#### **Token Naming Convention**

When creating a new token (a 1Password item, an API key, etc.), name it using:

```
[Scope/Machine]-[Service]-[Purpose]-[Type]
```

| Segment | Description | Example values |
| :---- | :---- | :---- |
| **Scope/Machine** | Where the token may be used: `global` if shared across every host, otherwise the specific hostname it's restricted to. | `global`, `vm`, `mac` |
| **Service** | The external system/API the token authenticates to. | `qodo`, `artifactory`, `github` |
| **Purpose** | What consumes the token -- the client, workflow, or access level it's scoped to. | `cli`, `npm`, `ci`, `readonly` |
| **Type** | The token's shape/kind. | `key`, `token`, `credential`, `pat` |

Examples:

- `global-qodo-cli-key` -- Qodo CLI API key, shared across every machine.
- `vm-artifactory-npm-token` -- Artifactory token scoped to npm registry auth, only used in the vm.

## **Implementation Guidelines**

- **Nix Store Leak Protection**: Never write secrets via standard `home.file` declarations. Always use `sops.templates` to render sensitive data to RAM-backed paths (e.g., `/run/user/1000/`) to prevent leaking plaintext into the world-readable Nix store.  
- **Lifecycle Management**: Use `systemd-tmpfiles` (Linux) and `launchd` agents (macOS) for dynamic cache cleanup of mutable tokens, ensuring no orphaned credentials persist on physical disk.

