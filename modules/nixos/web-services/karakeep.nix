{ config, lib, ... }:
let
  cfg = config.custom.web-services.karakeep;
  dataDir = "/var/lib/karakeep";
in
{
  options.custom.web-services.karakeep = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 18195;
    };
    doBackups = lib.mkEnableOption "";
  };

  config = lib.mkIf cfg.enable {
    sops = {
      secrets."karakeep/openrouter-api-key" = { };
      templates."karakeep.env" = {
        content = "OPENAI_API_KEY=${config.sops.placeholder."karakeep/openrouter-api-key"}";
        owner = config.users.users.karakeep.name;
        restartUnits = [ "karakeep-web.service" ];
      };
    };

    services.karakeep = {
      enable = true;
      browser.enable = false;
      environmentFile = config.sops.templates."karakeep.env".path;
      extraEnvironment = {
        PORT = lib.toString cfg.port;
        DISABLE_NEW_RELEASE_CHECK = "true";
        OCR_LANGS = "eng,deu";
        OPENAI_BASE_URL = "https://openrouter.ai/api/v1";
        INFERENCE_TEXT_MODEL = "deepseek/deepseek-v4.1-flash-1214";
        INFERENCE_IMAGE_MODEL = "deepseek/deepseek-v4.1-flash-1214";

        NEXT_CACHE_DIR = "/var/cache/karakeep";
        NEXTAUTH_URL = "https://${cfg.domain}";
      };
    };

    users = {
      users.meilisearch = {
        isSystemUser = true;
        group = config.users.groups.meilisearch.name;
      };
      groups.meilisearch = { };
    };

    systemd.services.meilisearch.serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = config.users.users.meilisearch.name;
      Group = config.users.groups.meilisearch.name;
      ReadWritePaths = lib.mkForce [ ];
    };

    custom = {
      services = {
        caddy.virtualHosts.${cfg.domain} = {
          inherit (cfg) port;
          allowedGroups = [ "client" ];
        };

        restic.backups.karakeep = lib.mkIf cfg.doBackups {
          conflictingServices = [
            "karakeep-web.service"
            "karakeep-workers.service"
          ];
          paths = [ dataDir ];
        };
      };

      persistence.directories = [
        dataDir
        "/var/lib/meilisearch"
      ];

      meta.sites.${cfg.domain} = {
        title = "Karakeep";
        icon = "karakeep";
      };
    };
  };
}
