{ config, pkgs, ... }:
let
  # The profile directory always holds the current generation's session file.
  sessionVars = "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh";
  profileBin = "${config.home.profileDirectory}/bin";
in
{
  # Nushell is the interactive login shell. Bash remains the fallback for
  # activation scripts and recovery.
  nushell = {
    enable = true;
    # extraEnv reads sessionVars directly. Home Manager's own loader runs
    # hm-session-vars.sh from a helper that inherits __HM_SESS_VARS_SOURCED, and
    # the file returns early while that marker is set, so a shell kept the
    # values of the generation the login session started with and a switch
    # never reached it.
    loadSessionVariables = false;
    settings = {
      show_banner = false;
      show_hints = true;
      history = {
        file_format = "sqlite";
        max_size = 100000;
        sync_on_enter = true;
        isolation = false;
      };
      completions.algorithm = "fuzzy";
      color_config.hints = "light_cyan";
    };
    extraEnv = ''
      # Load the session variables of the current Home Manager generation.
      # Home Manager's loader runs hm-session-vars.sh from a helper that
      # inherits __HM_SESS_VARS_SOURCED, and the file returns early while that
      # marker is set, which pinned every shell to the generation the login
      # session started with. Clear the marker for this read, apply only the
      # values that differ from the inherited environment, and let the PATH
      # block below merge the rest.
      try {
        let session_file = "${sessionVars}"
        let session_env = (^${pkgs.bash}/bin/bash --noprofile --norc -c 'unset __HM_SESS_VARS_SOURCED; . "$1" >/dev/null; exec env' _ $session_file)
        let current_env = $env
        let skip = [ "_" "SHLVL" "PWD" "OLDPWD" "_AST_FEATURES" "LAST_EXIT_CODE" ]
        let changed = (
          $session_env
          | lines
          | parse --regex '^(?<name>[A-Za-z_][A-Za-z0-9_]*)=(?<value>.*)$'
          | where {|row| $row.name not-in $skip }
          | where {|row|
              let current = (
                if $row.name in ($current_env | columns) {
                  $current_env | get $row.name
                } else {
                  null
                }
              )
              ($current == null) or ($current != $row.value)
            }
          | reduce --fold {} {|row, acc| $acc | insert $row.name $row.value }
        )
        load-env $changed
        # Nushell keeps PATH as a list, so split the shell's colon form back.
        if "PATH" in $changed {
          $env.PATH = ($changed.PATH | split row (char esep))
        }
      } catch { }

      # User-installed tools (dsh, hermes, ...) live in ~/.local/bin.
      # bash adds these explicitly, but nushell did not: it only saw them
      # when launched from a login shell. A GUI-launched kitty inherits
      # launchd's minimal PATH, so `dsh` was unrecognised while `node`
      # still worked via fnm. Listed here so nushell never depends on what
      # happened to launch it.
      #
      # Elevation tools live outside the store. NixOS keeps the setuid sudo
      # wrapper in /run/wrappers/bin and only prefixes that directory in
      # /etc/set-environment, which Nushell does not source. The standalone
      # host keeps its system profile in /run/system-manager/sw/bin, and the
      # foreign distros put sudo and run0 in /usr/bin. IDE terminals, TTY
      # logins, and sandboxes all hand Nushell a reduced environment, so the
      # three directories are listed here instead of inherited. Tern's shell
      # panes likewise need the Home Manager profile directory explicitly for
      # user packages such as omp.
      $env.PATH = ([
        "${profileBin}"
        ($env.HOME | path join ".nix-profile/bin")
        "/run/current-system/sw/bin"
        "/nix/var/nix/profiles/default/bin"
        ($env.HOME | path join ".npm-packages/bin")
        ($env.HOME | path join "bin")
        ($env.HOME | path join ".local/bin")
        "/run/wrappers/bin"
        "/run/system-manager/sw/bin"
        "/usr/bin"
      ] | append $env.PATH | uniq)

      # Node comes from fnm (official prebuilt releases) rather than
      # nixpkgs: source-built Node breaks @deepseek-ai/dsh's native
      # require-builtin addon. See modules/shared/packages.nix.
      # fnm exports $FNM_MULTISHELL_PATH/bin, not the multishell root,
      # so the /bin suffix matters. Guarded so a broken fnm can never
      # block shell startup.
      try {
        if (which fnm | is-not-empty) {
          let fnm_env = (^fnm env --json | from json)
          load-env $fnm_env
          $env.PATH = ($env.PATH | prepend ($fnm_env.FNM_MULTISHELL_PATH | path join "bin"))
        }
      } catch { }
    '';
    extraConfig = ''
      if $nu.is-interactive and (($env.TERM? | default "") != "dumb") and (which fastfetch | is-not-empty) {
        fastfetch --config ($env.HOME | path join ".config/fastfetch/config.jsonc")
        print ""
      }

      # Herdr and Kitty graphics terminals keep image placements when the text
      # screen clears, so the Fastfetch image survives Ctrl+L on its own. Delete
      # the Kitty image data before clearing the screen and scrollback.
      def clear-terminal [] {
        ^printf '\x1b_Ga=d,d=A\x1b\\\x1b[H\x1b[2J\x1b[3J'
      }
      alias clear = clear-terminal
      $env.config.keybindings = (($env.config.keybindings? | default []) | append {
        name: clear-terminal
        modifier: control
        keycode: char_l
        mode: [emacs, vi_normal, vi_insert]
        event: { send: executehostcommand, cmd: "clear-terminal" }
      })

      # Powerlevel10k only runs in zsh. This file builds the same lean prompt in
      # Nushell; see ../config/nushell/prompt.nu.
      source ${../config/nushell/prompt.nu}
    '';
    shellAliases = {
      pn = "pnpm";
      px = "pnpx";
      diff = "difft";
    };
  };
}
