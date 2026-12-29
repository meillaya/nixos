# One cache list for NixOS, nix-darwin, and the standalone Home Manager host.
{
  substituters = [
    "https://noctalia.cachix.org"
    "https://nix-community.cachix.org"
    "https://cache.nixos.org"
    # tack 2.x is newer than the frozen nixpkgs pin, so the updater builds it
    # from the flake pin. Its release cache keeps that from being a Rust build.
    "https://cache.manic.systems"
    # Rex Rune is built from source without its cache. The flake keeps its own
    # nixpkgs pin, so the cache matches the package derivation.
    "https://rex-rune.cachix.org"
    # DeepSeek Harness Nix builds the DSH CLI and its TUI bundle.
    "https://deepseek-harness-nix.cachix.org"
  ];

  trustedPublicKeys = [
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    # cache.manic.systems, the tack release cache (same entry as above).
    "cache.manic.systems-1:s6OZanN8Us8vRi0jVivP3qlMn0cYHBjBALKrNe5nH8s="
    "rex-rune.cachix.org-1:a4YAUumUdnqntmKL5x1x7tg5v6JQ7Th2S8oBIZlO71E="
    "deepseek-harness-nix.cachix.org-1:5NrkwLN9veNMhiINtU5ZeV4isXFhFsOwn6Ms7J1M+TA="
  ];
}
