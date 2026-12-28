# System-manager integration for Rubylight on the standalone host.
#
# The distribution owns kernel module loading, udev and ufw. This module writes
# the host-side rules the NixOS aspect also provides and reconciles the ufw
# rules that keep Moonlight clients out when ufw is active. ufw's rules live
# in its own mutable database, so the oneshot adds missing rules instead of
# owning /etc/ufw/user.rules.
{ config, lib, pkgs, ... }:

let
  cfg = config.standalone.rubylight;
  rubylight = pkgs.callPackage ../../pkgs/rubylight.nix { };

  firewallScript = pkgs.writeShellScript "rubylight-firewall" ''
    set -eu

    if [ ! -x /usr/bin/ufw ]; then
      exit 0
    fi

    status=$(/usr/bin/ufw status 2>/dev/null || true)
    case "$status" in
      "Status: active"*) ;;
      *) exit 0 ;;
    esac

    for port in 47984 47989 47990 47991 48010 8000; do
      /usr/bin/ufw allow "$port/tcp" >/dev/null
    done
    /usr/bin/ufw allow 47998:48010/udp >/dev/null
    /usr/bin/ufw allow 8001:8005/udp >/dev/null
    /usr/bin/ufw allow 8000/udp >/dev/null
    /usr/bin/ufw allow 5353/udp >/dev/null
  '';
in
{
  options.standalone.rubylight.enable = lib.mkEnableOption "Rubylight kernel modules, udev rules and ufw openings";

  config = lib.mkIf cfg.enable {
    environment.etc."modules-load.d/rubylight.conf".source =
      "${rubylight}/lib/modules-load.d/rubylight.conf";
    environment.etc."udev/rules.d/60-rubylight-input.rules".source =
      "${rubylight}/lib/udev/rules.d/60-rubylight-input.rules";

    systemd.services.rubylight-udev-reload = {
      description = "Reload udev rules for Rubylight and load uinput and uhid";
      wantedBy = [ "system-manager.target" ];
      before = [ "system-manager.target" ];
      after = [ "systemd-udevd.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "rubylight-udev-reload" ''
          ${pkgs.kmod}/bin/modprobe uinput || true
          ${pkgs.kmod}/bin/modprobe uhid || true
          ${pkgs.systemd}/bin/udevadm control --reload-rules
          ${pkgs.systemd}/bin/udevadm trigger --action=add --name-match=uinput || true
          ${pkgs.systemd}/bin/udevadm trigger --action=add --name-match=uhid || true
        '';
      };
    };

    systemd.services.rubylight-firewall = {
      description = "Open the Rubylight streaming ports in ufw";
      wantedBy = [ "system-manager.target" ];
      before = [ "system-manager.target" ];
      after = [ "cachyos-bootstrap.service" "ufw.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = firewallScript;
      };
    };
  };
}
