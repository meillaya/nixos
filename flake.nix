{
  description = "Personal NixOS and nix-darwin fleet: Den entities, Home Manager, and a separate distro flake";

  # No `inputs` attribute on purpose: `.tack/pins.toml` declares the pins and
  # `.tack/pins.lock.json` locks them. `.tack/default.nix` is the vendored
  # resolver, so evaluation needs no tack binary; `tack update` moves pins,
  # `tack look` shows what would move, `tack undo` walks it back.
  outputs =
    { self, ... }:
    let
      pins = (import ./.tack) { };
      # flake-parts builds `inputs'` from `self.inputs`, and every module under
      # modules/flake reads `inputs.self`, so both views must see the pins.
      self' = self // { inputs = pins; };
      inputs = pins // { self = self'; };
    in
    inputs.flake-parts.lib.mkFlake { self = self'; inherit inputs; } (inputs.import-tree ./modules/flake);
}
