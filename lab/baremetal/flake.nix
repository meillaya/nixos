{
  description = "Bare-metal OS lab: freestanding i386 kernel and a QEMU test harness";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-darwin" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAll (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            clang
            llvm
            lld
            nasm
            qemu
            gdb
            xorriso
            mtools
            gnumake
            file
          ];
          shellHook = ''
            echo "bmlab: make run | make test | make test-fail | make debug"
          '';
        };
      });
    };
}
