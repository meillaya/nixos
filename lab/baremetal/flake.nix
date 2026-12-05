{
  description = "Bare-metal OS lab: freestanding i386 kernels, UEFI and a QEMU test harness";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    rust-overlay.url = "github:oxalica/rust-overlay";
  };

  outputs = { self, nixpkgs, rust-overlay }:
    let
      systems = [ "x86_64-linux" "aarch64-darwin" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ rust-overlay.overlays.default ];
          };
          # rust-std for the UEFI target, so no_std builds find core without
          # -Z build-std and a nightly toolchain.
          rust = pkgs.rust-bin.stable.latest.default.override {
            targets = [ "x86_64-unknown-uefi" ];
          };
        in
        f pkgs rust);
    in
    {
      devShells = forAll (pkgs: rust: {
        default = pkgs.mkShell {
          # The PE/COFF target rejects -fPIC, which the cc wrapper injects by
          # default. The freestanding builds pass -fno-pic themselves.
          hardeningDisable = [ "pic" ];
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
            dosfstools
            rust
          ];
          shellHook = ''
            export OVMF_CODE=${pkgs.OVMF.fd}/FV/OVMF_CODE.fd
            export OVMF_VARS=${pkgs.OVMF.fd}/FV/OVMF_VARS.fd
            echo "bmlab: make test | test-sector | test-pm | test-hh | test-int | test-uefi | test-rust"
          '';
        };
      });
    };
}
