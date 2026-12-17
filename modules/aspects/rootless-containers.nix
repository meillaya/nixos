# Rootless container engines.
#
# Docker's stock NixOS module starts a system-wide daemon that runs as root,
# and the `docker` group that unlocks its socket is root-equivalent. This
# aspect makes rootless the only arrangement the flake ever produces:
#
#   NixOS  * the rootful daemon stays off and the user is not in the `docker`
#            group; `virtualisation.docker.rootless` runs dockerd as a per-user
#            service and exports DOCKER_HOST;
#          * podman ships with its rootless user socket, and the stock system
#            (root) socket is pinned off.
#   HM     * the separate rootless-containers-standalone aspect gives a
#            standalone (non-NixOS) home the rootless podman user socket, the
#            rootless Docker daemon, and a DOCKER_HOST aimed at the Docker
#            socket. Docker clients then get Docker Engine behavior, including
#            BuildKit builds and `docker exec`, while the podman CLI keeps its
#            own socket. No root daemon is involved on a foreign distro.
#   darwin * no host daemon or `docker` group here either. The shared package
#            list installs the Docker CLI and compose, and colima runs the
#            engine in a Lima VM, so no root process listens on the Mac.
{ den, ... }:
{
  den.aspects.rootless-containers = {
    nixos =
      { host, config, lib, ... }:
      let
        user = host.users.mei.identity.name;
      in
      {
        virtualisation.docker.enable = lib.mkForce false;
        virtualisation.docker.rootless = {
          enable = true;
          setSocketVariable = true;
          daemon.settings."log-driver" = "json-file";
        };

        virtualisation.podman.enable = true;
        # The upstream podman module also starts a system-wide socket whose
        # service runs as root; the rootless user socket replaces it.
        virtualisation.podman.dockerSocket.enable = lib.mkForce false;
        systemd.sockets.podman.wantedBy = lib.mkForce [ ];

        # A container egress controller such as Harbor's Docker sidecar builds
        # its policy from nftables NAT, redirect, and reject rules. The reject
        # and redirect expressions are modules that the kernel loads on first
        # use, so declare them at boot: a kernel without a matching module tree
        # then fails systemd-modules-load instead of a container policy.
        boot.kernelModules = [
          "nft_chain_nat"
          "nft_fib_inet"
          "nft_masq"
          "nft_nat"
          "nft_redir"
          "nft_reject"
          "nft_reject_inet"
        ];

        # Rootless sockets live in the user manager; lingering keeps them
        # reachable outside an interactive login session.
        users.users.${user}.linger = true;

        assertions = [
          {
            assertion = config.virtualisation.docker.rootless.enable;
            message = "rootless-containers: the rootless docker daemon must stay enabled";
          }
          {
            assertion = !config.virtualisation.docker.enable;
            message = "rootless-containers: the rootful docker daemon must never be enabled";
          }
          {
            assertion = !(lib.elem "docker" config.users.users.${user}.extraGroups);
            message = "rootless-containers: docker group membership grants root-equivalent socket access";
          }
          {
            assertion = !config.virtualisation.podman.dockerSocket.enable;
            message = "rootless-containers: podman's root system socket must never be enabled";
          }
        ];
      };
  };

  # Included only by the standalone `massive` home. On NixOS the system module
  # owns both sockets already, so this must not apply to a NixOS HM user.
  den.aspects.rootless-containers-standalone.homeManager =
    { pkgs, ... }:
    {
      systemd.user.packages = [ pkgs.podman ];
      systemd.user.sockets.podman = {
        Unit.Description = "Podman rootless API socket";
        Socket = {
          ListenStream = "%t/podman/podman.sock";
          SocketMode = "0660";
        };
        Install.WantedBy = [ "sockets.target" ];
      };
      # Docker clients talk to the rootless Docker daemon. Podman's crun
      # runtime cannot write /proc/self/oom_score_adj for an exec session on
      # this host: the user session inherits a raised score, an unprivileged
      # process cannot lower that score, and every `docker exec` through podman
      # fails with "OCI permission denied". The podman CLI ignores DOCKER_HOST
      # and keeps its own socket.
      home.sessionVariables.DOCKER_HOST = "unix://$XDG_RUNTIME_DIR/docker.sock";

      # The NixOS side gets rootless Docker from the system module; a
      # standalone (non-NixOS) home needs the same daemon as a per-user
      # service, which Home Manager can own. The packaged docker wrapper
      # already bundles rootlesskit, slirp4netns and fuse-overlayfs, so only
      # the network driver is set here. The daemon listens on
      # $XDG_RUNTIME_DIR/docker.sock, the address DOCKER_HOST above names.
      systemd.user.services.docker-rootless = {
        Unit = {
          Description = "Docker daemon (rootless)";
          After = [ "network.target" ];
          Wants = [ "network.target" ];
        };
        Service = {
          ExecStart = "${pkgs.docker}/bin/dockerd-rootless";
          Environment = [
            "DOCKERD_ROOTLESS_ROOTLESSKIT_NET=slirp4netns"
            "DOCKERD_ROOTLESS_ROOTLESSKIT_PORT_DRIVER=slirp4netns"
          ];
          Restart = "on-failure";
          RestartSec = "2s";
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
