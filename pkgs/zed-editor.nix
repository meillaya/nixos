# On a hybrid Intel/NVIDIA machine with the NVIDIA GPU on nouveau, Zed's
# Vulkan initialization chooses the discrete GPU and blocks in a nouveau
# channel preemption ioctl, so no window ever maps. Point Vulkan at the Intel
# ICD on those machines and leave the package untouched elsewhere.
{
  stdenv,
  makeWrapper,
  symlinkJoin,
  zed-editor,
}:
if !stdenv.hostPlatform.isLinux then
  zed-editor
else
  symlinkJoin {
    inherit (zed-editor) pname version meta;
    paths = [ zed-editor ];
    nativeBuildInputs = [ makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/zeditor --run '
        if [ -z "''${VK_DRIVER_FILES+x}" ] && [ -z "''${VK_ICD_FILENAMES+x}" ] \
          && [ -d /sys/bus/pci/drivers/nouveau ] \
          && { [ -d /sys/bus/pci/drivers/i915 ] || [ -d /sys/bus/pci/drivers/xe ]; } \
          && [ -r /run/opengl-driver/share/vulkan/icd.d/intel_icd.x86_64.json ]; then
          export VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/intel_icd.x86_64.json
        fi
      '
    '';
  }
