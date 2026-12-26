# Railway CLI 5.91.2 on this Apple-silicon host.
#
# nixpkgs currently pins 5.30.4, which is too old for `.railway/railway.ts`
# IaC plan/apply (requires 5.42.1+). Keep the nixpkgs package on all other
# hosts until the flake pin catches up.
{ lib, stdenvNoCC, fetchurl, railway, ... }:

if stdenvNoCC.hostPlatform.system == "aarch64-darwin" then
  stdenvNoCC.mkDerivation {
    pname = "railway";
    version = "5.91.2";

    src = fetchurl {
      url = "https://github.com/railwayapp/cli/releases/download/v5.91.2/railway-v5.91.2-aarch64-apple-darwin.tar.gz";
      hash = "sha256-xu5sgjeWFhqKi7IfybV2JFeAJU2839H4858SEmOfbLA=";
    };

    sourceRoot = ".";
    installPhase = ''
      install -Dm755 railway "$out/bin/railway"
    '';

    meta = {
      description = "Railway CLI";
      homepage = "https://github.com/railwayapp/cli";
      license = lib.licenses.mit;
      mainProgram = "railway";
    };
  }
else
  railway
