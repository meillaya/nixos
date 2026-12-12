# Steam for Darwin.
#
# nixpkgs' steam package is the Linux FHS wrapper, so the Mac needs this local
# package. Valve ships a signed bootstrap DMG, and the client downloads the
# full runtime into ~/Library/Application Support/Steam on first launch. The
# download URL always serves the current installer, so the hash pins the build.
{ stdenvNoCC, lib, _7zz, fetchurl }:

stdenvNoCC.mkDerivation {
  pname = "steam";
  version = "6.0";

  src = fetchurl {
    url = "https://cdn.fastly.steamstatic.com/client/installer/steam.dmg";
    hash = "sha256-4av7qqe+Pg9IoODUwxMjPgWGGx0mrzKDDdyDi+iPJpE=";
  };

  # 7zz extracts the HFS volume as a Steam/ directory holding the app bundle
  # plus a Finder symlink, so the install anchors on the app and drops the rest.
  sourceRoot = "Steam";
  nativeBuildInputs = [ _7zz ];

  dontBuild = true;

  installPhase = ''
    mkdir -p $out/Applications
    mv "Steam.app" $out/Applications/
  '';

  meta = {
    description = "Digital distribution platform for games";
    homepage = "https://store.steampowered.com/";
    license = lib.licenses.unfreeRedistributable;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
}
