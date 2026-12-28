# Nightjar desktop client for macOS.
#
# The release is one universal, ad-hoc signed DMG with Nightjar.app inside.
# nix-darwin copies the app bundle from environment.systemPackages into
# /Applications/Nix Apps. The app is not notarized, so macOS asks once before
# the first launch.
{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "nightjar-desktop";
  version = "8.1.6";

  src = fetchurl {
    url = "https://github.com/RamazanKara/nightjar/releases/download/v${finalAttrs.version}/nightjar-desktop-${finalAttrs.version}-macos-universal.dmg";
    hash = "sha256-SuN1sWHjWLBjvRsBv4tjyE1I/9SPKt75BFxhQXdHKTM=";
  };

  nativeBuildInputs = [ _7zz ];
  sourceRoot = ".";
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications
    cp -R "Nightjar.app" $out/Applications/
    runHook postInstall
  '';

  meta = {
    description = "Moonlight-protocol game-streaming client";
    homepage = "https://github.com/RamazanKara/nightjar";
    changelog = "https://github.com/RamazanKara/nightjar/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" "x86_64-darwin" ];
  };
})
