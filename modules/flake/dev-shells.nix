{ inputs, ... }:
{
  perSystem = { system, ... }:
    let pkgs = inputs.nixpkgs.legacyPackages.${system};
    in {
      devShells.default = with pkgs; mkShell {
        nativeBuildInputs = [
          bashInteractive
          bash-language-server
          git
          # The pin tool, at the version .tack's vendored resolver was generated
          # with. nixpkgs still ships tack 1.x, which cannot read the 2.x lock.
          inputs.tack.packages.${system}.default
          python3
          shellcheck
        ];
        shellHook = ''
          export EDITOR=vim
          # Run the working-tree zix when in the repo, else the flake's copy.
          zix() {
            local cli="$PWD/tools/zix/cli.py"
            [ -f "$cli" ] || cli="${inputs.self}/tools/zix/cli.py"
            python3 "$cli" "$@"
          }
        '';
      };
    };
}
