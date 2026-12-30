# Remote SSH for the standalone host through the Tailscale interface.
#
# system-manager vendors the NixOS OpenSSH module for sshd_config, authorized
# keys, and the host's sshd binary. The ufw rule opens port 22 only on
# tailscale0, so the server is not exposed on home Wi-Fi or the internet.
{ config, lib, pkgs, ... }:

let
  cfg = config.standalone.ssh;
  keys = [ (import ../../lib/keys.nix).github ];

  firewallScript = pkgs.writeShellScript "ssh-firewall" ''
    set -eu

    if [ ! -x /usr/bin/ufw ]; then
      exit 0
    fi

    status=$(/usr/bin/ufw status 2>/dev/null || true)
    case "$status" in
      "Status: active"*) ;;
      *) exit 0 ;;
    esac

    /usr/bin/ufw allow in on tailscale0 to any port 22 proto tcp >/dev/null
  '';
in
{
  options.standalone.ssh.enable = lib.mkEnableOption "OpenSSH reachable from the Tailscale interface";

  config = lib.mkIf cfg.enable {
    services.openssh = {
      enable = true;
      openFirewall = false;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    users.users.${config.standalone.userName}.openssh.authorizedKeys.keys = keys;

    # The system-manager OpenSSH module leaves host keys to the host
    # distribution, and a fresh install has none yet. Generate missing host
    # keys with Nix ssh-keygen before the vendored sshd unit validates its
    # configuration.
    systemd.services.ssh-host-keys = {
      description = "Generate missing SSH host keys";
      wantedBy = [ "system-manager.target" ];
      before = [ "ssh-system-manager.service" ];
      after = [ "cachyos-bootstrap.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.openssh}/bin/ssh-keygen -A";
      };
    };

    systemd.services.ssh-system-manager = {
      wants = [ "ssh-host-keys.service" ];
      unitConfig.After = lib.mkForce "network.target auditd.service ssh-host-keys.service cachyos-bootstrap.service";
    };

    systemd.services.ssh-firewall = {
      description = "Allow SSH from Tailscale in ufw";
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
