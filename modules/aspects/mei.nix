{ den, inputs, ... }:
let
  osIdentity =
    { host, user, ... }:
    let
      inherit (user) identity;
    in
    {
      name = "machine-identity/${identity.name}@${host.name}";

      nixos =
        { pkgs, ... }:
        {
          environment.shells = with pkgs; [ nushell bashInteractive ];
          users.users.${identity.name}.shell = pkgs.nushell;
        };

      darwin =
        { pkgs, lib, ... }:
        {
          environment.shells = with pkgs; [ nushell bashInteractive ];
          users.users.${identity.name}.shell = pkgs.nushell;

          # The primary admin is intentionally not a nix-darwin managed user,
          # so reconcile only its shell without taking account ownership.
          system.activationScripts.postActivation.text = lib.mkAfter ''
            desired_shell=/run/current-system/sw/bin/nu
            if [[ ! -x "$systemConfig/sw/bin/nu" ]]; then
              printf >&2 'error: configured Nushell is not executable: %s\n' "$systemConfig/sw/bin/nu"
              exit 1
            fi

            current_shell=$(/usr/bin/dscl . -read /Users/${identity.name} UserShell)
            current_shell="''${current_shell#UserShell: }"
            if [[ "$current_shell" != "$desired_shell" ]]; then
              /usr/bin/dscl . -create /Users/${identity.name} UserShell "$desired_shell"
            fi
          '';
        };
    };
in
{
  den.aspects.mei = {
    includes = [
      den.batteries.define-user
      den.batteries.primary-user
      osIdentity
    ];

    homeManager = { config, pkgs, lib, ... }: {
      # Declarative Zen Browser (shared fragment drives identical spaces, pins,
      # settings, policies, and shortcuts on every host with the mei user).
      # Cross-machine parity comes from the stable space/pin ids in the
      # fragment, never from profile-folder copying.
      imports = [
        inputs.zen-browser.homeModules.beta
        (import ../shared/config/zen.nix)
      ];
      home.packages = [
        # Herdr agent multiplexer; nixpkgs currently provides the latest release.
        pkgs.herdr
      ];
      gtk.gtk4.theme = config.gtk.theme;
      home.file = (import ../shared/files.nix { inherit config pkgs lib; }) // {
        # Activation replaces the linked config with a private copy; stop the
        # next switch from treating that copy as a foreign file.
        ".ssh/config".force = true;
      };

      # `programs.ssh` (modules/shared/home-manager.nix) links ~/.ssh/config
      # into the read-only store, so the live file carries the store owner and
      # mode 0444. OpenSSH accepts a config owned by root, but a user namespace
      # (the FHS wrapper of a GUI app, an agent sandbox) leaves that owner
      # unmapped, so the file reads as `nobody` and every `git push` over SSH
      # stops with "Bad owner or permissions on ~/.ssh/config"
      # (nix-community/home-manager#322). Replace the link with a 0600 copy
      # after the generation links.
      home.activation.fixSshConfigPermissions =
        lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          ${pkgs.coreutils}/bin/install -d -m 0700 "$HOME/.ssh"

          # The link exists only on the switch that changes the generated
          # config; later switches leave the copy in place.
          if [ -L "$HOME/.ssh/config" ]; then
            $VERBOSE_ECHO "ssh: installing $HOME/.ssh/config as a private copy"
            generated="$(${pkgs.coreutils}/bin/readlink -f "$HOME/.ssh/config")"
            $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 0600 "$generated" "$HOME/.ssh/config"
          fi

          if [ -e "$HOME/.ssh/config" ] && [ ! -L "$HOME/.ssh/config" ]; then
            $DRY_RUN_CMD ${pkgs.coreutils}/bin/chmod 0600 "$HOME/.ssh/config"
          fi
        '';

      # `programs.git.signing` (in shared/home-manager.nix) points at
      # ~/.ssh/git_signing_ed25519.pub and sets commit.gpgsign = true, but nothing
      # ever created the keypair. On a fresh machine every commit fails with
      # "Couldn't load public key ~/.ssh/git_signing_ed25519.pub: No such file or
      # directory".
      #
      # The key is generated rather than shipped because it is per-machine
      # identity: never regenerate over an existing key, so the identity stays
      # stable across activations. The public half is kept in allowed_signers so
      # `git log --show-signature` verifies without an "Unable to open allowed keys
      # file" warning (gpg.ssh.allowedSignersFile points there too).
      home.activation.setupGitSigningKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        key="${config.home.homeDirectory}/.ssh/git_signing_ed25519"
        allowed="${config.home.homeDirectory}/.ssh/allowed_signers"
        sshdir="${config.home.homeDirectory}/.ssh"

        if [ ! -f "$key" ]; then
          $VERBOSE_ECHO "git-signing: generating $key"
          mkdir -p "$sshdir"
          chmod 700 "$sshdir"
          $DRY_RUN_CMD ${pkgs.openssh}/bin/ssh-keygen \
            -t ed25519 \
            -f "$key" \
            -N "" \
            -C "git signing key"
          chmod 600 "$key"
          chmod 644 "$key.pub"
        fi

        # Refresh allowed_signers when it is missing or has drifted, so
        # verification always matches the live key.
        if [ ! -f "$allowed" ] || ! grep -qF "$(cat "$key.pub")" "$allowed"; then
          $VERBOSE_ECHO "git-signing: refreshing $allowed"
          $DRY_RUN_CMD printf '%s %s\n' "nathanagbomed@proton.me" "$(cat "$key.pub")" > "$allowed"
          chmod 644 "$allowed"
        fi
      '';

      # Authoritative GitHub SSH key. The keypair is escrowed in
      # `secrets/github-ssh.yaml` (sops/age, tracked in the repo), so every host
      # reaches the same GitHub identity through `home-switch` / `build-switch`
      # instead of a hand-copied key. `id_github` is the identity the shared SSH
      # config tries first for github.com; `id_ed25519` is the path
      # `sops.age.sshKeyPaths` expects, so it
      # is filled in only when it does not exist; an existing per-machine key is
      # never overwritten, because it may be that machine's age identity.
      #
      # Decrypting needs an age identity: `$SOPS_AGE_KEY_FILE`, else
      # ~/.config/sops/age/keys.txt (the `&workstation` recipient). Without one
      # the step warns and leaves the machine untouched instead of failing the
      # switch. The store must be git-tracked before the first switch: flake
      # evaluation only sees tracked files, and this is a path literal.
      home.activation.installGithubSshKey =
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          store=${../../secrets/github-ssh.yaml}
          identity="''${SOPS_AGE_KEY_FILE:-${config.home.homeDirectory}/.config/sops/age/keys.txt}"
          sshdir="${config.home.homeDirectory}/.ssh"
          key="$sshdir/id_github"
          legacy="$sshdir/id_ed25519"

          if [ ! -f "$identity" ]; then
            printf '%s\n' "github-ssh-key: no age identity at $identity; skipping (place keys.txt or set SOPS_AGE_KEY_FILE, then re-run activation)" >&2
          else
            tmp="$(mktemp)"
            pub="$(mktemp)"
            chmod 600 "$tmp"  # ssh-keygen refuses group/world-readable keys

            if SOPS_AGE_KEY_FILE="$identity" ${pkgs.sops}/bin/sops --input-type yaml --output-type binary --decrypt --extract '["github-ssh-private-key"]' "$store" > "$tmp" 2>/dev/null \
              && [ -s "$tmp" ] \
              && ${pkgs.openssh}/bin/ssh-keygen -y -f "$tmp" > "$pub" 2>/dev/null; then
              chmod 644 "$pub"
              mkdir -p "$sshdir"
              chmod 700 "$sshdir"

              if [ ! -f "$key" ] || ! cmp -s "$tmp" "$key"; then
                $VERBOSE_ECHO "github-ssh-key: installing $key"
                $DRY_RUN_CMD install -m 600 "$tmp" "$key"
              fi

              if [ ! -e "$legacy" ]; then
                $VERBOSE_ECHO "github-ssh-key: installing $legacy"
                $DRY_RUN_CMD install -m 600 "$tmp" "$legacy"
                $DRY_RUN_CMD install -m 644 "$pub" "$legacy.pub"
              fi
            else
              printf '%s\n' "github-ssh-key: could not decrypt or validate secrets/github-ssh.yaml with $identity; leaving $key alone" >&2
            fi

            rm -f "$tmp" "$pub"
          fi
        '';
      programs = (import ../shared/home-manager.nix { inherit config pkgs lib; })
        // (import ../shared/shell/nushell.nix { inherit config pkgs; });
    };
  };
}
