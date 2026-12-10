{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.custom.services.forgejo-runner;
in
{
  options.custom.services.forgejo-runner = {
    enable = lib.mkEnableOption "";
    forgejoUrl = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    runnerUuid = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "";
    };
    maxConcurrentJobs = lib.mkOption {
      type = lib.types.int;
    };
  };

  config = lib.mkIf cfg.enable {
    sops.secrets."forgejo-runner/token" = { };

    services.forgejo-runner = {
      instances.default = {
        enable = true;
        secrets.server.connections.default.token_url = config.sops.secrets."forgejo-runner/token".path;
        settings = {
          server.connections.default = {
            url = cfg.forgejoUrl;
            uuid = cfg.runnerUuid;
          };
          runner = {
            capacity = cfg.maxConcurrentJobs;
            labels = [ "nixos:host" ];
          };
        };
        hostPackages = lib.mkOptionDefault [
          pkgs.jq
          pkgs.nix
        ];
      };
    };

    systemd.services.forgejo-runner-default = {
      restartIfChanged = false;
      preStart = ''mkdir -p "$HOME/tmp"'';
      postStop = ''rm -rf "$HOME/tmp"'';
    };

    nix.settings.allowed-users = [ "forgejo-runner-default" ];

    custom = {
      networking.overlay.accessGroups = [ "automation" ];

      persistence.directories = [ "/var/lib/private/forgejo-runner" ];
      
      services.nixos-reconcile.rebootOnUnitChange = [ "forgejo-runner-default.service" ];
    };
  };
}
