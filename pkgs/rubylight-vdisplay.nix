# Rubylight's optional Linux virtual display kernel module.
#
# Upstream ships it as a DKMS package for Arch and CachyOS. NixOS builds the
# same module against the host kernel and loads it at boot; the DRM device it
# registers gives the compositor and Rubylight a virtual output. The kernel
# interface was tested on 6.18 and 7.3, and the Makefile probes the headers
# instead of guessing from the kernel version.
{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
}:
let
  src = fetchFromGitHub {
    owner = "RamazanKara";
    repo = "Rubylight";
    tag = "v8.1.6";
    hash = "sha256-CiE+9GFr7f3/vPbyYOutjllkekE/JRq8ag5P+hwf47Y=";
  };
in
stdenv.mkDerivation {
  pname = "rubylight-vdisplay";
  version = "8.1.6-${kernel.version}";

  inherit src;

  sourceRoot = "source/kernel/rubylight-vdisplay";

  hardeningDisable = [ "pic" ];

  nativeBuildInputs = kernel.moduleBuildDependencies;

  makeFlags = kernelModuleMakeFlags ++ [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "INSTALL_MOD_PATH=${placeholder "out"}"
    "INSTALL_MOD_DIR=updates"
  ];

  installTargets = [ "modules_install" ];

  postInstall = ''
    install -Dm644 ${src}/packaging/dkms/60-rubylight-vdisplay.rules \
      $out/lib/udev/rules.d/60-rubylight-vdisplay.rules
  '';

  meta = {
    description = "Rubylight virtual display kernel module";
    homepage = "https://github.com/RamazanKara/Rubylight";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
  };
}
