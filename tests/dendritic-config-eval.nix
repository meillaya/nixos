{ flake ? builtins.getFlake ("path:" + toString ../.) }:
let
  # Inputs live in .tack now and the flake declares none, so `flake.inputs` is
  # empty. The resolver is the single source here too.
  inputs = import ../.tack { };
  policy = import ../lib/nixpkgs.nix { inherit inputs; };
  policyConfig = policy.config;
  policyLinuxPkgs = policy.mkPkgs "x86_64-linux";
  nixos = flake.nixosConfigurations.remembrance.config;
  entropy = flake.darwinConfigurations.entropy.config;
  massive = flake.homeConfigurations.massive.config;
  system = flake.systemConfigs.massive.config;
  lib = inputs.nixpkgs.lib;
  packageName = package: package.pname or package.name or (builtins.baseNameOf (toString package));
  hasPackages = names: packages:
    let present = map packageName packages;
    in builtins.all (name: builtins.elem name present) names;
  tryDrvPath = package: builtins.tryEval package.drvPath;
in
assert builtins.attrNames flake.nixosConfigurations == [
  "antagony"
  "remembrance"
];
assert builtins.attrNames (flake.darwinConfigurations or { }) == [ "entropy" ];
assert builtins.attrNames (flake.homeConfigurations or { }) == [ "massive" ];
assert builtins.attrNames (flake.systemConfigs or { }) == [ "massive" ];
assert !(flake ? machineAuthority);
assert !(flake ? iso);
assert !(flake ? isoConfig);

# The personal NixOS hosts use the shared label contract.
assert nixos.fileSystems."/".device == "/dev/disk/by-label/NIXROOT";
assert nixos.fileSystems."/".fsType == "btrfs";
assert builtins.elem "subvol=@root" nixos.fileSystems."/".options;
assert nixos.fileSystems."/boot".device == "/dev/disk/by-label/NIXBOOT";
assert nixos.fileSystems."/nix".neededForBoot;
assert !(nixos ? nixConfig);

# Personal hosts keep their desktop and identity, but no enrollment values.
assert nixos.networking.hostName == "remembrance";
assert nixos.system.stateVersion == "21.05";
assert nixos.users.users.mei.uid == 1000;
assert nixos.users.users.mei.home == "/home/mei";
assert nixos.users.groups.users.gid == 100;
assert nixos.users.users.mei.isNormalUser;
assert nixos.programs.niri.enable;
assert nixos.services.greetd.enable;
assert nixos.services.displayManager.noctalia-greeter.enable;
assert nixos.services.displayManager.noctalia-greeter.settings.session.default == "Niri";
assert !(nixos.services.xserver.displayManager.lightdm.enable);
assert nixos.programs.noctalia.enable;
assert nixos.hardware.enableRedistributableFirmware;
assert nixos.hardware.bluetooth.enable;
assert nixos.hardware.cpu.intel.updateMicrocode;
assert nixos.hardware.cpu.amd.updateMicrocode;
assert nixos.services.pipewire.enable;
assert nixos.services.power-profiles-daemon.enable;
assert nixos.services.upower.enable;
assert nixos.networking.networkmanager.enable;
assert hasPackages [ "ghostty" "obsidian" "noctalia" "luciole" "docker" "docker-compose" ] (
  nixos.home-manager.users.mei.home.packages ++ nixos.environment.systemPackages
);
# Rubylight is the streaming host on every Linux host; Nightjar is the client
# on Linux and macOS.
assert hasPackages [ "rubylight" "nightjar-desktop" ] (
  nixos.home-manager.users.mei.home.packages ++ nixos.environment.systemPackages
);
assert builtins.hasAttr "rubylight" nixos.home-manager.users.mei.systemd.user.services;
assert nixos.home-manager.users.mei.systemd.user.services.rubylight.Service ? ExecStartPre;
assert lib.elem "uhid" nixos.boot.kernelModules;
assert lib.elem "rubylight_vdisplay" nixos.boot.kernelModules;
assert builtins.any (p: packageName p == "rubylight-vdisplay") nixos.boot.extraModulePackages;
assert builtins.any (p: packageName p == "intel-media-driver") nixos.hardware.graphics.extraPackages;
assert nixos.users.groups ? rubylight;
assert lib.elem "rubylight" nixos.users.users.mei.extraGroups;
assert lib.elem 47984 nixos.networking.firewall.allowedTCPPorts;
assert lib.elem 47991 nixos.networking.firewall.allowedTCPPorts;
assert lib.elem 8000 nixos.networking.firewall.allowedTCPPorts;
assert lib.elem 8000 nixos.networking.firewall.allowedUDPPorts;
assert lib.any (range: range.from == 47998 && range.to == 48010) nixos.networking.firewall.allowedUDPPortRanges;
assert lib.any (range: range.from == 8001 && range.to == 8005) nixos.networking.firewall.allowedUDPPortRanges;
assert packageName nixos.users.users.mei.shell == "nushell";
# The shared Home Manager payload applies to the NixOS hosts too.
assert nixos.home-manager.users.mei.home.activation ? fixSshConfigPermissions;
# Zen Browser: Sine is the Linux mod manager; Tidy Tabs is gone.
assert nixos.home-manager.users.mei.programs.zen-browser.profiles.meillaya.sine.enable;
assert !(entropy.home-manager.users.mei.programs.zen-browser.profiles.meillaya.sine.enable);
assert !(nixos.home-manager.users.mei.home.file ? "/home/mei/.config/zen/8lze40dp.Default Profile/chrome/sine-mods/ai-tabgroups-zenbrowser");
assert nixos.home-manager.users.mei.home.activation ? zenRemoveTidyTabs;
assert lib.hasInfix "ai-tabgroups-zenbrowser" nixos.home-manager.users.mei.home.activation.zenRemoveTidyTabs.data;
assert nixos.home-manager.users.mei.programs.zen-browser.profiles.meillaya.settings."browser.tabs.allow_transparent_browser" == false;
assert lib.hasInfix "Managed by Nix" nixos.home-manager.users.mei.programs.zen-browser.profiles.meillaya.userContent;
assert nixos.home-manager.users.mei.home.file ? "/home/mei/.config/zen/8lze40dp.Default Profile/chrome/userContent.css";
# Rex uses the official client on macOS and Rex Rune on Linux. The official
# rex package supplies the Linux server unit, terminfo entry, and ssh guard.
assert nixos.home-manager.users.mei.programs.rex.enable;
assert nixos.home-manager.users.mei.programs.rex.package == null;
assert nixos.home-manager.users.mei.services.rex.enable;
assert packageName nixos.home-manager.users.mei.services.rex.package == "rex";
assert hasPackages [ "rex-rune" ] (
  nixos.home-manager.users.mei.home.packages ++ nixos.environment.systemPackages
);
assert nixos.home-manager.users.mei.home.file ? ".terminfo/x/xterm-rex";
assert entropy.home-manager.users.mei.programs.rex.enable;
assert packageName entropy.home-manager.users.mei.programs.rex.package == "rex";
assert !entropy.home-manager.users.mei.services.rex.enable;
assert !(hasPackages [ "rex-rune" ] (
  entropy.home-manager.users.mei.home.packages ++ entropy.environment.systemPackages
));
assert massive.programs.rex.enable;
assert massive.programs.rex.package == null;
assert massive.services.rex.enable;
assert packageName massive.services.rex.package == "rex";
assert hasPackages [ "rex-rune" ] massive.home.packages;
assert massive.home.file ? ".terminfo/x/xterm-rex";
# Memoria runs on the Linux workstations and the standalone host, with the
# fork settings declared in modules/aspects/memoria.nix.
assert nixos.home-manager.users.mei.programs.hex.enable;
assert nixos.home-manager.users.mei.programs.hex.autostart;
assert nixos.home-manager.users.mei.programs.hex.installModel;
assert nixos.home-manager.users.mei.programs.hex.settings."dictation_processing.rules.enabled";
assert massive.programs.hex.enable;
assert massive.programs.hex.settings."insertion.enabled";
assert !(entropy.home-manager.users.mei.programs ? hex);
# Zellij loads the same custom configuration everywhere and keeps its default
# colours.
assert nixos.home-manager.users.mei.programs.zellij.enable;
assert !(nixos.home-manager.users.mei.programs.zellij.settings ? theme);
assert lib.hasInfix "keybinds preset=\"default\"" nixos.home-manager.users.mei.programs.zellij.extraConfig;
assert nixos.home-manager.users.mei.programs.zellij.layouts ? main;
assert nixos.home-manager.users.mei.programs.zellij.layouts ? dev;
assert nixos.home-manager.users.mei.programs.zellij.layouts ? monitor;
assert entropy.home-manager.users.mei.programs.zellij.enable;
assert !(entropy.home-manager.users.mei.programs.zellij.settings ? theme);
assert entropy.home-manager.users.mei.programs.zellij.settings.copy_command == "pbcopy";
assert massive.programs.zellij.enable;
assert !(massive.programs.zellij.settings ? theme);
assert massive.programs.zellij.settings.default_layout == "main";
assert lib.hasInfix "zellij:tab-bar" massive.programs.zellij.layouts.main;
# NixOS Ghostty uses the same Catppuccin Mocha config as the standalone host.
assert lib.hasInfix "theme = Catppuccin Mocha" (
  nixos.home-manager.users.mei.home.file.".config/ghostty/config".text
);
assert lib.hasInfix "theme = Catppuccin Mocha" (
  nixos.home-manager.users.mei.home.file.".config/ghostty/config.ghostty".text
);
# omp and Tern run on the NixOS workstations, the Mac, and the standalone
# host. omp comes from its flake input; Tern comes from pkgs/tern.nix.
assert nixos.home-manager.users.mei.programs.omp.enable;
assert entropy.home-manager.users.mei.programs.omp.enable;
assert massive.programs.omp.enable;
assert hasPackages [ "omp" "tern" ] (
  nixos.home-manager.users.mei.home.packages ++ nixos.environment.systemPackages
);
assert hasPackages [ "omp" "tern" ] entropy.home-manager.users.mei.home.packages;
assert hasPackages [ "omp" "tern" ] massive.home.packages;
# Herdr installs the TUI, desktop app, and core runtime on every host. The
# layout, theme, and mod files are real copies made by activation because the
# app loads images and hot reloads mods only from real files.
assert hasPackages [ "herdr" "herdr-core" "herdr-desktop" ] (
  nixos.home-manager.users.mei.home.packages ++ nixos.environment.systemPackages
);
assert hasPackages [ "herdr" "herdr-core" "herdr-desktop" ] entropy.home-manager.users.mei.home.packages;
assert hasPackages [ "herdr" "herdr-core" "herdr-desktop" ] massive.home.packages;
assert hasPackages [ "herdr-desktop" ] entropy.environment.systemPackages;
assert !(nixos.home-manager.users.mei.home.file ? ".config/herdr-app/layouts");
assert !(nixos.home-manager.users.mei.home.file ? ".config/herdr-app/mods");
assert !(nixos.home-manager.users.mei.home.file ? ".config/herdr-app/themes");
assert nixos.home-manager.users.mei.home.activation ? installHerdrLayouts;
assert lib.hasInfix "herdr-layouts" (
  nixos.home-manager.users.mei.home.activation.installHerdrLayouts.data
);
assert lib.hasInfix "company-agents" (
  nixos.home-manager.users.mei.home.activation.installHerdrLayouts.data
);
assert lib.hasInfix "onboarding = false" (
  nixos.home-manager.users.mei.home.file.".config/herdr/config.toml".text
);
# DeepSeek Harness installs the CLI and its TUI profile on every host. The
# dsh-tui wrapper runs the managed nix-tui profile through the Home Manager
# profile, leaving plain dsh's default profile unchanged.
assert hasPackages [ "dsh" "dsh-tui" ] nixos.home-manager.users.mei.home.packages;
assert hasPackages [ "dsh" "dsh-tui" ] entropy.home-manager.users.mei.home.packages;
assert hasPackages [ "dsh" "dsh-tui" ] massive.home.packages;
assert nixos.home-manager.users.mei.programs.dsh.enable;
assert entropy.home-manager.users.mei.programs.dsh.enable;
assert massive.programs.dsh.enable;
assert hasPackages [ "dsh-tui" ] nixos.home-manager.users.mei.programs.dsh.profiles.tui.bundles;
assert hasPackages [ "dsh-tui" ] entropy.home-manager.users.mei.programs.dsh.profiles.tui.bundles;
assert hasPackages [ "dsh-tui" ] massive.programs.dsh.profiles.tui.bundles;
assert builtins.all (
  packages:
  lib.any (
    package:
    packageName package == "dsh-tui"
    && lib.hasInfix "--profile nix-tui" (package.text or "")
  ) packages
) [
  nixos.home-manager.users.mei.home.packages
  entropy.home-manager.users.mei.home.packages
  massive.home.packages
];
assert nixos.home-manager.users.mei.home.activation ? dsh;
assert entropy.home-manager.users.mei.home.activation ? dsh;
assert massive.home.activation ? dsh;
# Aeri installs the wrapped release binary on every host, and the macOS app
# bundle also sits in systemPackages so nix-darwin copies it to Nix Apps.
assert hasPackages [ "aeri" ] nixos.home-manager.users.mei.home.packages;
assert hasPackages [ "aeri" ] entropy.home-manager.users.mei.home.packages;
assert hasPackages [ "aeri" ] entropy.environment.systemPackages;
assert hasPackages [ "aeri" ] massive.home.packages;
# Steam comes from the local DMG package because nixpkgs' steam is Linux only.
assert hasPackages [ "steam" ] (
  entropy.home-manager.users.mei.home.packages ++ entropy.environment.systemPackages
);
# Docker is the CLI plus compose everywhere; the Mac adds colima for its VM.
assert hasPackages [ "docker" "docker-compose" "colima" ] (
  entropy.home-manager.users.mei.home.packages ++ entropy.environment.systemPackages
);
assert hasPackages [ "nightjar-desktop" ] (
  entropy.home-manager.users.mei.home.packages ++ entropy.environment.systemPackages
);
# The NixOS hosts already provide the PAM helper wrapper that Nix-built
# Noctalia expects. The standalone layer mirrors the same wrapper.
assert nixos.security.wrappers.unix_chkpwd.setuid;
assert entropy.networking.hostName == "entropy";
assert entropy.users.users.mei.home == "/Users/mei";
# Luciole is Linux only, so the macOS host must not import its module.
assert !(entropy.home-manager.users.mei.programs ? luciole);

# The standalone host keeps its own Home Manager and system-manager layers.
assert massive.home.username == "mei";
assert massive.home.homeDirectory == "/home/mei";
assert massive.programs.nushell.enable;

# `programs.ssh` links ~/.ssh/config from the store, where a user namespace
# reads the owner as `nobody` and OpenSSH rejects the file. Activation replaces
# the link with a 0600 copy.
assert massive.home.file.".ssh/config".force;
assert lib.hasInfix "install -m 0600" massive.home.activation.fixSshConfigPermissions.data;
assert builtins.hasAttr "podman" massive.systemd.user.sockets;
assert builtins.isAttrs flake.systemConfigs.massive;

# system-manager owns the non-NixOS desktop plumbing: the GPU driver tree, the
# Nix settings the distribution's nix.conf includes, and the data disk mount.
assert massive.targets.genericLinux.enable;
assert !massive.targets.genericLinux.gpu.enable;
assert !(massive.xdg.configFile ? "nix/nix.conf");
assert lib.hasInfix "trusted-users = root @wheel" system.environment.etc."nix/nix.custom.conf".text;
assert lib.any (rule: lib.hasInfix "/run/opengl-driver" rule) system.systemd.tmpfiles.rules;
assert lib.any (rule: lib.hasInfix "amdgpu-coredump" rule) system.systemd.tmpfiles.rules;
assert builtins.hasAttr "amdgpu-coredump" system.systemd.services;

# The standalone host owns its locale, timezone, and virtual console through
# system-manager. The values match the CachyOS install they replace.
assert lib.hasInfix "LANG=en_CA.UTF-8" system.environment.etc."locale.conf".text;
assert lib.hasInfix "KEYMAP=us" system.environment.etc."vconsole.conf".text;
assert builtins.hasAttr "localtime" system.environment.etc;
assert lib.hasInfix "max-size" system.environment.etc."docker/daemon.json".text;

# Generation expiry has two owners: Home Manager expires and collects the
# user's profiles, and system-manager expires the system-manager and root
# profiles. The root unit leaves store collection to Determinate Nix.
assert massive.nix.gc.automatic;
assert massive.nix.gc.options == "--delete-older-than 14d";
assert builtins.hasAttr "nix-generation-expire" system.systemd.services;
assert builtins.hasAttr "nix-generation-expire" system.systemd.timers;
assert system.systemd.timers.nix-generation-expire.timerConfig.OnCalendar == [ "monthly" ];
assert system.systemd.timers.nix-generation-expire.timerConfig.Persistent;
assert system.systemd.timers.nix-generation-expire.timerConfig.RandomizedDelaySec == "1h";
assert builtins.hasAttr "sysctl-apply" system.systemd.services;
assert lib.hasInfix "sysctl -e --system" (toString system.systemd.services.sysctl-apply.serviceConfig.ExecStart);
assert system.systemd.services.sysctl-apply.restartTriggers != [ ];
assert builtins.hasAttr "nix-store-layout" system.systemd.services;
assert builtins.hasAttr "snapper-retention" system.systemd.services;
assert !(lib.elem "linux-cachyos-lts" system.standalone.cachyos.packages);

# Boot autologin starts Niri once, then a session ends at the Noctalia Greeter.
assert system.environment.etc."greetd/config.toml".replaceExisting;
assert lib.hasInfix "command = \"/usr/bin/noctalia-greeter-session\"" system.environment.etc."greetd/config.toml".text;
assert lib.hasInfix "[initial_session]" system.environment.etc."greetd/config.toml".text;
assert lib.hasInfix "command = \"/usr/bin/niri-session\"" system.environment.etc."greetd/config.toml".text;
assert lib.hasInfix "user = \"mei\"" system.environment.etc."greetd/config.toml".text;
assert lib.hasInfix "default = \"Niri\"" system.environment.etc."noctalia-greeter/greeter.toml".text;
assert lib.hasInfix "default = \"mei\"" system.environment.etc."noctalia-greeter/greeter.toml".text;
assert lib.hasInfix "theme = \"Adwaita\"" system.environment.etc."noctalia-greeter/greeter.toml".text;
assert lib.any (rule: lib.hasInfix "display-manager.service" rule && lib.hasInfix "/usr/lib/systemd/system/greetd.service" rule) system.systemd.tmpfiles.rules;
assert builtins.hasAttr "noctalia-greeter-config" system.systemd.services;
assert lib.elem "lib32-gamescope" system.standalone.cachyos.packages;
assert !(lib.any (package: package.name == "gamescope-hdr-session") system.environment.systemPackages);
assert lib.hasInfix "Storage=persistent" system.environment.etc."systemd/journald.conf.d/99-gaming.conf".text;
assert lib.hasInfix "kernel.yama.ptrace_scope = 0" system.environment.etc."sysctl.d/99-gaming-ptrace.conf".text;
assert lib.any (mount: mount.where == "/mnt/970" && mount.what == "LABEL=970EVO") system.systemd.mounts;
assert builtins.hasAttr "data-disk-ownership" system.systemd.services;

# The standalone host declares its login account, shell list, PAM helper, and
# CachyOS package/bootstrap state through system-manager.
assert system.users.users.mei.uid == 1000;
assert system.users.users.mei.group == "mei";
assert system.users.groups.mei.gid == 1000;
assert packageName system.users.users.mei.shell == "nushell";
assert lib.hasInfix "/run/system-manager/sw/bin/nu" system.environment.etc.shells.text;
assert system.security.wrappers.unix_chkpwd.setuid;
assert lib.hasInfix "unix_chkpwd" (toString system.security.wrappers.unix_chkpwd.source);
assert builtins.hasAttr "cachyos-bootstrap" system.systemd.services;
assert builtins.hasAttr "openrgb-udev-reload" system.systemd.services;
assert lib.elem "yay" system.standalone.cachyos.packages;
assert lib.elem "cachyos-gaming-meta" system.standalone.cachyos.packages;
assert lib.elem "cachyos-gaming-applications" system.standalone.cachyos.packages;
assert lib.elem "wine-mono" system.standalone.cachyos.packages;
assert lib.elem "winetricks" system.standalone.cachyos.packages;
assert lib.elem "mangohud" system.standalone.cachyos.packages;
assert lib.elem "gamemode" system.standalone.cachyos.packages;
assert lib.elem "fish" system.standalone.cachyos.removePackages;
assert lib.elem "sddm" system.standalone.cachyos.removePackages;
assert lib.elem "greetd" system.standalone.cachyos.packages;
assert lib.elem "noctalia-greeter" system.standalone.cachyos.packages;
assert lib.hasInfix "i2c-dev" system.environment.etc."modules-load.d/i2c-dev.conf".text;
assert builtins.hasAttr "udev/rules.d/60-openrgb.rules" system.environment.etc;
assert builtins.hasAttr "systemd/user/app-steam@.service.d/10-system-manager-path.conf" system.environment.etc;
assert lib.hasInfix "Environment=PATH=/usr/local/sbin" system.environment.etc."systemd/user/app-steam@.service.d/10-system-manager-path.conf".text;

# OpenSSH rejects included files owned by neither root nor the caller. The
# systemd proxy drop-in is root-owned and a user namespace sandbox cannot see
# host root, so the system ssh_config must not include the drop-in directory.
assert !(lib.hasInfix "Include /etc/ssh/ssh_config.d" system.environment.etc."ssh/ssh_config".text);
assert massive.home.file ? ".local/bin/steam";
assert hasPackages [ "openrgb" "nushell" ] system.environment.systemPackages;
# NixOS hosts take Hydra from nixpkgs; massive keeps the pinned Hydra build.
assert lib.any (
  p: packageName p == "hydralauncher" && p.version == policyLinuxPkgs.hydralauncher.version
) nixos.home-manager.users.mei.home.packages;
assert hasPackages [ "hydralauncher" "game-trainer" "gaming-health" "cheat-engine" "luciole" ] massive.home.packages;
assert builtins.hasAttr "rubylight" massive.systemd.user.services;
assert massive.systemd.user.services.rubylight.Service ? ExecStartPre;
assert hasPackages [ "rubylight" "nightjar-desktop" ] massive.home.packages;
assert builtins.hasAttr "rubylight-udev-reload" system.systemd.services;
assert builtins.hasAttr "rubylight-firewall" system.systemd.services;
assert builtins.hasAttr "nightjar-udev-reload" system.systemd.services;
assert system.standalone.rubylight.enable;
assert system.standalone.nightjar.enable;
assert system.standalone.ssh.enable;
assert system.services.openssh.enable;
assert !system.services.openssh.settings.PasswordAuthentication;
assert !system.services.openssh.settings.KbdInteractiveAuthentication;
assert system.services.openssh.settings.PermitRootLogin == "no";
assert builtins.hasAttr "ssh/authorized_keys.d/mei" system.environment.etc;
assert builtins.hasAttr "ssh-system-manager" system.systemd.services;
assert lib.elem "ssh-host-keys.service" system.systemd.services.ssh-system-manager.wants;
assert builtins.hasAttr "ssh-host-keys" system.systemd.services;
assert builtins.hasAttr "ssh-firewall" system.systemd.services;
assert lib.elem "openssh" system.standalone.cachyos.packages;
assert massive.programs.ssh.settings.massive.data.HostName == "massive-1.tailf8e61e.ts.net";
assert massive.home.file ? ".local/share/applications/game-trainer.desktop";
assert !(flake.packages.x86_64-linux ? thyx);

# Package policy still resolves the requested unfree packages.
assert !(policyConfig ? allowBroken);
# One audited insecure exception: glances propagates python-jose, which the
# 2026-11-11 nixpkgs marks insecure (CVE-2026-120459). Keep the list exact so
# any further exception is a deliberate policy edit. See lib/nixpkgs.nix.
assert policyConfig.permittedInsecurePackages == [ "python3.14-python-jose-3.5.0" ];
assert !(policyConfig ? allowUnfree);
assert policyConfig.allowInsecure == false;
assert policyConfig ? allowUnfreePredicate;
assert (tryDrvPath policyLinuxPkgs.google-chrome).success;
assert (tryDrvPath policyLinuxPkgs.obsidian).success;
assert !(tryDrvPath policyLinuxPkgs.steam).success;

assert builtins.attrNames flake.apps.x86_64-linux == [
  "build"
  "build-switch"
  "clean"
  "home-news"
  "home-switch"
  "nh"
  "search-pkgs"
  "tack"
  "update"
  "zix"
];
assert builtins.attrNames (flake.apps.aarch64-darwin or { }) == [
  "build"
  "build-switch"
  "clean"
  "search-pkgs"
  "tack"
  "update"
  "zix"
];

"dendritic-config-eval=PASS"
