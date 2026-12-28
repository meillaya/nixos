# Rubylight game-streaming host.
#
# Linux only: the NixOS workstations and the standalone `massive` host include
# this aspect. The package carries the host, web console, MCP helper and
# Vulkan limiter layer. The Home Manager payload installs the user package and
# the user service; NixOS and system-manager own the kernel modules, udev
# rule and firewall openings.
#
# The unit omits upstream's `--service-stop-source systemd`: that path probes
# /usr/bin/systemctl for Rubylight's pre-login boot target, and NixOS has no
# /usr/bin/systemctl. The normal desktop session mode still stops cleanly on
# SIGTERM, and the pre-login target is not enabled here.
{ den, ... }:
let
  module =
    { config, lib, pkgs, ... }:
    let
      rubylight = pkgs.callPackage ../../pkgs/rubylight.nix { };
      configDir = "${config.xdg.configHome}/rubylight";
      ensureWebrtc = pkgs.writeShellScript "rubylight-webrtc-config" ''
        set -eu
        file=${lib.escapeShellArg "${configDir}/sunshine.conf"}
        ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg configDir}
        if [ ! -e "$file" ]; then
          printf 'webrtc_server = true\n' > "$file"
        elif ! ${pkgs.gnugrep}/bin/grep -qE '^[[:space:]]*webrtc_server[[:space:]]*=' "$file"; then
          printf '\nwebrtc_server = true\n' >> "$file"
        fi
      '';
    in
    {
      home.packages = [ rubylight ];

      systemd.user.services.rubylight = {
        Unit = {
          Description = "Rubylight game streaming host";
          Documentation = [ "https://github.com/RamazanKara/Rubylight/blob/main/docs/linux.md" ];
          ConditionUser = "!root";
          PartOf = [ "graphical-session.target" ];
          After = [
            "graphical-session-pre.target"
            "pipewire.service"
            "wireplumber.service"
            "gamescope-session.service"
          ];
          StartLimitIntervalSec = 60;
          StartLimitBurst = 5;
        };
        Service = {
          Type = "exec";
          ExecStart = "${rubylight}/lib/rubylight/butterpollo --config-dir ${configDir}";
          Restart = "on-failure";
          RestartForceExitStatus = [ 75 ];
          RestartSec = "2s";
          TimeoutStopSec = "20s";
          KillMode = "mixed";
          Delegate = true;
          UMask = "0077";
          # Enable WebRTC on first start without overwriting a console choice.
          ExecStartPre = [ ensureWebrtc ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
in
{
  den.aspects.rubylight = {
    provides.to-users.homeManager = module;
    homeManager = module;

    nixos =
      { pkgs, ... }:
      let
        rubylight = pkgs.callPackage ../../pkgs/rubylight.nix { };
      in
      {
        services.udev.packages = [ rubylight ];
        # The NixOS base loads uinput; uhid is new for the virtual controllers.
        boot.kernelModules = [ "uhid" ];

        networking.firewall = {
          # Moonlight HTTP, HTTPS, console, guest/play and RTSP ports, plus
          # the WebRTC signalling WebSocket.
          allowedTCPPorts = [ 47984 47989 47990 47991 48010 8000 ];
          # Video, control, audio, microphone and RTSP data ports, plus the
          # WebRTC media and guest media ports.
          allowedUDPPortRanges = [
            { from = 47998; to = 48010; }
            { from = 8001; to = 8005; }
          ];
          # Local network discovery (mDNS) and WebRTC TV discovery.
          allowedUDPPorts = [ 5353 8000 ];
        };
      };
  };
}
