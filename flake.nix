{
  description = "External Packages for NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Plain source trees used by the programs.natsumi module (modules/natsumi.nix).
    # scripts/update-natsumi.sh bumps the natsumi tag below and refreshes both locks.
    fx-autoconfig = {
      url = "github:MrOtherGuy/fx-autoconfig";
      flake = false;
    };
    # Pinned to a tagged release (the repo doesn't publish release assets).
    natsumi = {
      url = "github:greeeen-dev/natsumi-browser/v6.12.5";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, fx-autoconfig, natsumi, ... }:
    let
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
        mocktail = pkgs.callPackage ./packages/mocktail.nix { };
        elixiroffice = pkgs.callPackage ./packages/elixiroffice.nix { };
        ventoy = pkgs.callPackage ./packages/ventoy.nix { };
        openidea = pkgs.callPackage ./packages/openidea.nix { };
        iloader = pkgs.callPackage ./packages/iloader.nix { };
        ladybird = pkgs.callPackage ./packages/ladybird.nix { };
        lsm-installer = pkgs.callPackage ./packages/lsm-installer.nix { };
        reims-installer = (pkgs.callPackage ./packages/lsm-installer.nix { }).passthru.installReimsFhs;
        doubletake = pkgs.callPackage ./packages/doubletake.nix { };
        bibata-material-cursor = pkgs.callPackage ./packages/bibata-material-cursor.nix { };
        browser-ext-sync = pkgs.callPackage ./packages/browser-ext-sync.nix { };
        prism-download-manager = pkgs.callPackage ./packages/prism-download-manager.nix { };
        yapfast = pkgs.callPackage ./packages/yapfast.nix { };
        tauridium = pkgs.callPackage ./packages/tauridium.nix { };
      };

      # `pkgs.browser-ext-sync`: declarative Web Store extensions for Helium +
      # ungoogled-chromium (see packages/browser-ext-sync.nix).
      #
      # `pkgs.ungoogled-chromium-base` is the ungoogled-chromium as it was when this
      # overlay ran. The browser-extensions module builds `.wrapped` from it, so a
      # later overlay that replaces `pkgs.ungoogled-chromium` with `.wrapped`
      # doesn't cause infinite recursion. Keep this overlay BEFORE such overrides.
      overlays.default = final: prev: {
        antra = final.callPackage ./packages/antra.nix { };
        browser-ext-sync = final.callPackage ./packages/browser-ext-sync.nix { };
        elixiroffice = final.callPackage ./packages/elixiroffice.nix { };
        flacora = final.callPackage ./packages/flacora.nix { };
        ladybird = final.callPackage ./packages/ladybird.nix { };
        lsm-installer = final.callPackage ./packages/lsm-installer.nix { };
        reims-installer = (final.callPackage ./packages/lsm-installer.nix { }).passthru.installReimsFhs;
        prism-download-manager = final.callPackage ./packages/prism-download-manager.nix { };
        prismNativeHost = final.prism-download-manager.nativeMessagingHost;
        ungoogled-chromium-base = prev.ungoogled-chromium;
      };

      nixosModules.natsumi = mkNatsumiModule { isHomeManager = false; };
      homeManagerModules.natsumi = mkNatsumiModule { isHomeManager = true; };

      # programs.hydra-rpc (see modules/hydra-rpc.nix)
      homeManagerModules.hydra-rpc = mkHydraRpcModule;

      # programs.nix-rpc: idle NixOS Discord presence fallback.
      homeManagerModules.nix-rpc = mkNixRpcModule;

      # programs.{ungoogled-chromium,helium}.extensions (see modules/browser-extensions.nix)
      homeManagerModules.browser-extensions = ./modules/browser-extensions.nix;
    };
}
