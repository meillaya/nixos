# System-manager integration for Nightjar on the standalone host.
#
# Only the Steam Controller hidraw rule is installed. USB forwarding needs the
# upstream helper and polkit policy, which the Linux package leaves out.
{ config, lib, pkgs, ... }:

let
  cfg = config.standalone.nightjar;
  nightjar = pkgs.callPackage ../../pkgs/nightjar.nix { };
in
{
  options.standalone.nightjar.enable = lib.mkEnableOption "Nightjar controller udev rule";

  config = lib.mkIf cfg.enable {
    environment.etc."udev/rules.d/70-nightjar-steam-controller.rules".source =
      "${nightjar}/lib/udev/rules.d/70-nightjar-steam-controller.rules";

    systemd.services.nightjar-udev-reload = {
      description = "Reload udev rules for Nightjar controllers";
      wantedBy = [ "system-manager.target" ];
      before = [ "system-manager.target" ];
      after = [ "systemd-udevd.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "nightjar-udev-reload" ''
          ${pkgs.systemd}/bin/udevadm control --reload-rules
          ${pkgs.systemd}/bin/udevadm trigger --subsystem-match=hidraw --action=change || true
        '';
      };
    };
  };
}
