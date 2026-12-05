# programs.hydra-rpc -- Discord Rich Presence for Hydra/Wine/UMU games.
#
# Yapfast (or any arRPC-capable client) exposes the Discord IPC socket at
# $XDG_RUNTIME_DIR/discord-ipc-0, so hydra-rpc talks to it directly; no
# separate arRPC server is needed.
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.hydra-rpc;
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
      default = true;
      description = ''
        Only report processes that carry a Hydra marker. Set to false to
        report games whichever launcher started them.
      '';
    };

    blocklist = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf lib.types.str);
      default = null;
      example = [ "umu.exe" ];
      description = ''
        Executable names that must never be reported as games. hydra-rpc
        replaces its built-in list with this one, so set the full list
        (including the upstream entries), not just your additions. Leave as
        null to use hydra-rpc's built-in blocklist.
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
        "somegame.exe" = {
          id = "123456789012345678";
          name = "Some Game";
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

    xdg.configFile."hydra-rpc/config.json".text = builtins.toJSON (
      lib.recursiveUpdate (
        {
          config_version = 1;
          hydra_only = cfg.hydraOnly;
          overrides = cfg.overrides;
        }
        // lib.optionalAttrs (cfg.blocklist != null) {
          blocklist = cfg.blocklist;
        }
      ) cfg.settings
    );

    systemd.user.services.hydra-rpc = {
      Unit = {
        Description = "Discord Rich Presence for Hydra/Wine games";
        # Restart whenever the generated config changes (blocklist, override,
        # setting, etc.), so a switch picks it up immediately.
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
