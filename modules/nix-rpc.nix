{ self }:
{ config, lib, pkgs, ... }:

let
  cfg = config.programs.nix-rpc;
  package = self.packages.${pkgs.stdenv.hostPlatform.system}.nix-rpc;
in
{
  options.programs.nix-rpc = {
    enable = lib.mkEnableOption "NixOS Discord Rich Presence";

    clientId = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "123456789012345678";
      description = "Discord Application ID for an application named NixOS.";
    };

    installationDate = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "2024-04-15";
      description = ''
        NixOS installation date in ISO format. If null, nix-rpc uses the
        modification date of /etc/machine-id as the first-boot timestamp.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.clientId != "";
        message = "programs.nix-rpc.clientId must be set to a Discord Application ID.";
      }
    ];

    home.packages = [ package ];

    systemd.user.services.nix-rpc = {
      Unit = {
        Description = "NixOS Discord Rich Presence fallback";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${package}/bin/nix-rpc";
        Restart = "on-failure";
        RestartSec = 5;
        Environment = [ "NIX_RPC_CLIENT_ID=${cfg.clientId}" ]
          ++ lib.optional (cfg.installationDate != null)
            "NIX_RPC_INSTALL_DATE=${cfg.installationDate}";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
