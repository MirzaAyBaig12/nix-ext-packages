{
  description = "External Packages for NixOS";

  # Inputs are pinned with tack (.tack/pins.toml), update them with `tack update`.
  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) { overrides = args.tackOverrides or { }; };
      inherit (inputs) nixpkgs fx-autoconfig natsumi;
      system = "x86_64-linux";
      # Antra is licensed under the Elastic License 2.0, which nixpkgs marks
      # unfree; the consuming system already sets nixpkgs.config.allowUnfree.
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      mkNatsumiModule = import ./modules/natsumi.nix { inherit fx-autoconfig natsumi; };
      mkHydraRpcModule = import ./modules/hydra-rpc.nix { inherit self; };
      mkNixRpcModule = import ./modules/nix-rpc.nix { inherit self; };
    in
    {
      packages.${system} = {
        antra = pkgs.callPackage ./packages/antra.nix { };
        sklauncher = pkgs.callPackage ./packages/sklauncher.nix { };
        hydra-launcher = pkgs.callPackage ./packages/hydra-launcher.nix { };
        hydra-rpc = pkgs.callPackage ./packages/hydra-rpc.nix { };
        nix-rpc = pkgs.callPackage ./packages/nix-rpc.nix { };
        flacora = pkgs.callPackage ./packages/flacora.nix { };
        free-download-manager = pkgs.callPackage ./packages/free-download-manager.nix { };
        mocktail = pkgs.callPackage ./packages/mocktail.nix { };
        ventoy = pkgs.callPackage ./packages/ventoy.nix { };
        openidea = pkgs.callPackage ./packages/openidea.nix { };
        iloader = pkgs.callPackage ./packages/iloader.nix { };
        ladybird = pkgs.callPackage ./packages/ladybird.nix { };
        doubletake = pkgs.callPackage ./packages/doubletake.nix { };
        rusty-teams = pkgs.callPackage ./packages/rusty-teams.nix { };
        bibata-material-cursor = pkgs.callPackage ./packages/bibata-material-cursor.nix { };
        yapfast = pkgs.callPackage ./packages/yapfast.nix { };
        tauridium = pkgs.callPackage ./packages/tauridium.nix { };
        rt-pdf = pkgs.callPackage ./packages/rt-pdf.nix { };
        thunderbird-tray = pkgs.callPackage ./packages/thunderbird-tray.nix { };
        betterbird = pkgs.callPackage ./packages/betterbird.nix { };
      };

      # pinned .crx files, by name (crx.json, see scripts/update-crx.sh)
      crx = builtins.mapAttrs (
        name: e:
        builtins.fetchurl {
          name = "${name}-${e.version}.crx";
          inherit (e) url;
          sha256 = e.hash;
        }
      ) (builtins.fromJSON (builtins.readFile ./crx.json));

      overlays.default = final: prev: {
        antra = final.callPackage ./packages/antra.nix { };
        flacora = final.callPackage ./packages/flacora.nix { };
        ladybird = final.callPackage ./packages/ladybird.nix { };
      };

      nixosModules.natsumi = mkNatsumiModule { isHomeManager = false; };
      homeManagerModules.natsumi = mkNatsumiModule { isHomeManager = true; };

      # programs.hydra-rpc (see modules/hydra-rpc.nix)
      homeManagerModules.hydra-rpc = mkHydraRpcModule;

      # programs.nix-rpc: idle NixOS Discord presence fallback.
      homeManagerModules.nix-rpc = mkNixRpcModule;
    };
}
