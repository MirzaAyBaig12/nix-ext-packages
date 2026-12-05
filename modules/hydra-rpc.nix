# programs.hydra-rpc -- home-manager module for the hydra-rpc package.
#
# Discord Rich Presence for Hydra/Wine/UMU games. Yapfast (or any arRPC-capable
# client) exposes the Discord IPC socket at $XDG_RUNTIME_DIR/discord-ipc-0, so
# hydra-rpc talks to it directly; no separate arRPC server is needed.
#
#   programs.hydra-rpc = {
#     enable = true;
#     hydraOnly = true;
#     overrides."somegame.exe" = {
#       id = "123456789012345678";
#       name = "Some Game";
#     };
#   };
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.hydra-rpc;

  # hydra-rpc's `blocklist` REPLACES its built-in list (config keys are merged
  # with `dict.update`), so mirror DEFAULT_CONFIG's entries here and extend
  # them. Unity ships a crash handler next to every player build; Discord's
  # detectable DB maps `unitycrashhandler64.exe` to an unrelated app
  # ("Spellcraft"), which otherwise shows up as the game that is running.
  defaultBlocklist = [
    "winedevice.exe"
    "services.exe"
    "plugplay.exe"
    "explorer.exe"
    "svchost.exe"
    "rundll32.exe"
    "start.exe"
    "wineboot.exe"
    "winecfg.exe"
    "control.exe"
    "taskmgr.exe"
    "regedit.exe"
    "uninstaller.exe"
    "iexplore.exe"
    "notepad.exe"
    "cmd.exe"
    "conhost.exe"
    "rpcss.exe"
    "wininit.exe"
    "winlogon.exe"
    "csrss.exe"
    "umu.exe"
    "unitycrashhandler.exe"
    "unitycrashhandler32.exe"
    "unitycrashhandler64.exe"
  ];
in
{
  options.programs.hydra-rpc = {
    enable = lib.mkEnableOption "Discord Rich Presence for Hydra/Wine games";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.hydra-rpc;
      defaultText = lib.literalExpression "nix-ext-packages.packages.${pkgs.stdenv.hostPlatform.system}.hydra-rpc";
      description = "The hydra-rpc package to run.";
    };

    hydraOnly = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Only report processes that carry a Hydra marker. Set to false to
        report games whichever launcher started them.
      '';
    };

    blocklist = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = defaultBlocklist;
      description = ''
        Executable names that must never be reported as games. This replaces
        hydra-rpc's built-in blocklist, so the default here includes both the
        upstream entries and the Unity crash handlers.
      '';
    };

    overrides = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            id = lib.mkOption {
              type = lib.types.str;
              description = "Discord application ID (all-digit snowflake).";
            };
            name = lib.mkOption {
              type = lib.types.str;
              description = "Game name shown in Discord.";
            };
          };
        }
      );
      default = { };
      example = {
        "frickbears3.exe" = {
          id = "1565578280424308866";
          name = "Five Nights at Frickbear's 3";
        };
      };
      description = ''
        Map executable names (case-insensitive) to Discord application IDs.
        Use this for games missing from Discord's detectable database, or whose
        executables are not listed there.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      example = {
        poll_seconds = 5;
        activity_refresh_seconds = 60;
      };
      description = ''
        Extra hydra-rpc config.json settings, merged over the declarative
        defaults. See the upstream DEFAULT_CONFIG for available keys.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    # The watcher does not need a display, so it can start with the user
    # manager and reconnect when the Discord client comes up later.
    xdg.configFile."hydra-rpc/config.json".text = builtins.toJSON (
      lib.recursiveUpdate {
        config_version = 1;
        hydra_only = cfg.hydraOnly;
        blocklist = cfg.blocklist;
        overrides = cfg.overrides;
      } cfg.settings
    );

    systemd.user.services.hydra-rpc = {
      Unit = {
        Description = "Discord Rich Presence for Hydra/Wine games";
        # Restart whenever the generated config changes (new blocklist entry,
        # override, setting, etc.), so a switch picks it up immediately.
        X-Restart-Triggers = [ config.xdg.configFile."hydra-rpc/config.json".source ];
      };
      Service = {
        ExecStart = "${cfg.package}/bin/hydra-rpc";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
