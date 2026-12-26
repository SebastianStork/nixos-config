{
  config,
  self,
  lib,
  ...
}:
let
  cfg = config.custom.web-services.freshrss;
  inherit (config.services.freshrss) dataDir;
in
{
  options.custom.web-services.freshrss = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    doBackups = lib.mkEnableOption "";
  };

  config = lib.mkIf cfg.enable {
    assertions = lib.singleton {
      assertion = self.lib.isPrivateDomain cfg.domain;
      message = self.lib.mkUnprotectedMessage "FreshRSS";
    };

    services.freshrss = {
      enable = true;
      baseUrl = "https://${cfg.domain}";
      webserver = "caddy";
      # Render the upstream PHP handler as a Caddy snippet, not a second listener.
      virtualHost = "(freshrss)";
      defaultUser = "seb";
      authType = "none";
      api.enable = true;
    };

    services.caddy.virtualHosts."(freshrss)".logFormat = null;

    custom = {
      services = {
        caddy.virtualHosts.${cfg.domain} = {
          extraConfig = "import freshrss";
          allowedGroups = [ "client" ];
          forwardAuth = {
            enable = true;
            bypassPaths = [
              "/api/greader.php"
              "/api/greader.php/*"
              "/api/index.php"
            ];
          };
        };

        restic.backups.freshrss = lib.mkIf cfg.doBackups {
          conflictingServices = [
            "freshrss-updater.service"
            "phpfpm-freshrss.service"
          ];
          paths = [ dataDir ];
        };
      };

      persistence.directories = [ dataDir ];

      meta.sites.${cfg.domain} = {
        title = "FreshRSS";
        icon = "freshrss";
        checkPath = "/api/index.php";
      };
    };
  };
}
