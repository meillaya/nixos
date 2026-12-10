{
  inputs,
  userName,
  homeDirectory,
}:
{ config, pkgs, lib, ... }:

let
  standalone-files = import ./files.nix { inherit pkgs; };
in
{
  imports = [ ../linux/home-manager.nix ];

  # Podman is the Nix-provided package on a foreign distro: CachyOS packages
  # no podman and therefore no /etc/containers, which podman searches for its
  # signature policy and registry list. Without these user-level files every
  # `podman run`/pull fails with "no policy.json file found". The policy is
  # the upstream containers/image default (no signature requirement) and the
  # registry list makes unqualified image names resolve against docker.io.
  xdg.configFile."containers/policy.json".text = builtins.toJSON {
    default = [ { type = "insecureAcceptAnything"; } ];
  };
  xdg.configFile."containers/registries.conf".text = ''
    unqualified-search-registries = ["docker.io"]
  '';

  home = {
    enableNixpkgsReleaseCheck = false;
    username = lib.mkDefault userName;
    homeDirectory = lib.mkDefault homeDirectory;
    packages = import ./packages.nix { inherit pkgs inputs; };
    file = standalone-files // {
      # Noctalia launches Steam through systemd, where ./cachyos.nix sets the
      # host PATH on the service. This wrapper covers a Steam launch from a
      # terminal, where the user PATH still puts Nix coreutils ahead of the
      # host tools.
      ".local/bin/steam".source = pkgs.writeScript "steam-host-path" ''
        #!/bin/sh
        unset LD_LIBRARY_PATH LD_PRELOAD
        export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
        exec /usr/bin/steam "$@"
      '';

      # opencode lives in ~/Documents/opencode-isolated, which holds the
      # launcher and the VERSION file that launcher reads. A wrapper in a PATH
      # directory makes `oc` work from any project directory.
      ".local/bin/oc".source = pkgs.writeScript "oc" ''
        #!/bin/sh
        launcher="$HOME/Documents/opencode-isolated/oc"
        if [ ! -x "$launcher" ]; then
          printf 'oc: launcher not found at %s\n' "$launcher" >&2
          exit 1
        fi
        exec "$launcher" "$@"
      '';
    };
    sessionVariables = {
      BROWSER = "zen-beta";
      TERM = "xterm-256color";
      QT_QPA_PLATFORMTHEME = "qt5ct";
      GTK_THEME = "adw-gtk3-dark";
      # Java 21 (LTS), matching the Gradle daemon JVM criteria used by the
      # Android projects. Do not bump: JDK 25/26 would not satisfy a
      # "Compatible with Java 21" toolchain criterion and would collide with
      # this JDK on bin/java in the same profile.
      JAVA_HOME = "${pkgs.openjdk.home}";
    };
    sessionPath = [
      "${config.home.homeDirectory}/.local/bin"
    ];
    stateVersion = "25.11";
  };

  # `nix-collect-garbage` only frees paths that are already unreachable. The
  # `--delete-older-than` argument is what expires the generation links that
  # keep old Home Manager and `nix profile` closures alive. Run it as the user:
  # a root collector does not scan /home/mei, which is why the root-only clean
  # app never pruned these generations. Fourteen days keeps two weeks of
  # rollback, and the current generation is always protected.
  #
  # system-manager has no nix.gc option, so the system-manager and root
  # profiles get their own expiry unit in ./system.nix. The two run at
  # different times and Nix serializes garbage collection with its global lock.
  nix.gc = {
    automatic = true;
    dates = "Sun 03:30";
    randomizedDelaySec = "2h";
    persistent = true;
    options = "--delete-older-than 14d";
  };

  # system-manager owns /run/opengl-driver (see ./system.nix), so the user-level
  # gpu module would build a second driver tree and then warn on every switch
  # that the live symlink points at the other one.
  targets.genericLinux.enable = true;
  targets.genericLinux.gpu.enable = false;
  fonts.fontconfig = {
    enable = true;
    # The desktop theme (GTK + KDE) declares Fira Sans as the UI font; make
    # the generic `sans-serif` family resolve to it too so apps that ask for
    # a generic family (e.g. mpv OSD, Chromium fallbacks) render the same
    # system font instead of silently substituting Noto Sans.
    defaultFonts.sansSerif = [ "Fira Sans" ];
  };

  programs = {
    gpg.enable = true;
    home-manager.enable = true;
  };
}
