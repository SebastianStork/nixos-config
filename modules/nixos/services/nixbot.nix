{
  config,
  inputs,
  lib,
  options,
  self,
  allHosts,
  ...
}:
let
  cfg = config.custom.services.nixbot;

  webhookRoute = proxy: ''
    @nixbotWebhook {
      method POST
      path /webhooks/gitea
    }
    handle @nixbotWebhook {
      ${proxy}
    }
    handle {
      respond 404
    }
  '';
in
{
  imports = [ inputs.nixbot.nixosModules.nixbot ];

  options.custom.services.nixbot = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8010;
    };
    webhookIngress = {
      enable = lib.mkEnableOption "";
      domain = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "";
      };
    };
    oauthClientId = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
    };
    admin = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "SebastianStork";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.webhookIngress.enable {
      assertions = lib.singleton {
        assertion =
          config.custom.networking.underlay.isPublic && !self.lib.isPrivateDomain cfg.webhookIngress.domain;
        message = self.lib.mkInvalidConfigMessage "Nixbot webhook ingress" "the ingress must use a public host and domain";
      };

      custom.services.caddy.virtualHosts.${cfg.webhookIngress.domain}.extraConfig =
        let
          origin =
            allHosts
            |> lib.attrValues
            |> lib.filter (host: host.config.custom.services.nixbot.enable)
            |> self.lib.exactlyOne "Nixbot backend"
            |> (host: host.config.custom.services.nixbot.domain);
        in
        webhookRoute "reverse_proxy https://hooks.${origin}";
    })

    (
      let
        oauthEnabled = cfg.oauthClientId != null;
        webhookIngressHost =
          allHosts
          |> lib.attrValues
          |> lib.filter (host: host.config.custom.services.nixbot.webhookIngress.enable)
          |> self.lib.exactlyOne "Nixbot webhook ingress";
      in
      lib.mkIf cfg.enable {
        assertions = lib.singleton {
          assertion = self.lib.isPrivateDomain cfg.domain;
          message = self.lib.mkUnprotectedMessage "Nixbot";
        };

        sops.secrets = {
          "nixbot/codeberg-token".restartUnits = [ "nixbot.service" ];
          "nixbot/codeberg-oauth-secret" = lib.mkIf oauthEnabled {
            restartUnits = [ "nixbot.service" ];
          };
        };

        services.nixbot = {
          enable = true;
          # See https://github.com/Mic92/nixbot/pull/300
          packages.nixbot = options.services.nixbot.packages.nixbot.default.overrideAttrs {
            postPatch = ''
              substituteInPlace nixbot/forge/gitea.py \
                --replace-fail 'f"{url}&page={page}", headers=self.auth_headers()' \
                               'f"{url}&page={page}", headers=self.auth_headers(), timeout=10.0'
            '';
          };
          inherit (cfg) domain port;
          useHTTPS = true;
          webhookBaseUrl = "https://${webhookIngressHost.config.custom.services.nixbot.webhookIngress.domain}";
          nginx.enable = false;
          admins = [ "gitea:${cfg.admin}" ];
          gitea = {
            enable = true;
            instanceUrl = "https://codeberg.org";
            tokenFile = config.sops.secrets."nixbot/codeberg-token".path;
            topic = null;
            oauthId = cfg.oauthClientId;
            oauthSecretFile =
              if oauthEnabled then config.sops.secrets."nixbot/codeberg-oauth-secret".path else null;
          };
        };

        systemd.sockets.nixbot.socketConfig.ListenStream = lib.mkForce "127.0.0.1:${lib.toString cfg.port}";

        custom = {
          services.caddy.virtualHosts = {
            ${cfg.domain} = {
              inherit (cfg) port;
              allowedGroups = [ "client" ];
              allowTrustedUnderlay = false;
            };
            "hooks.${cfg.domain}" = {
              extraAllowedHosts = [ webhookIngressHost.config.networking.hostName ];
              allowTrustedUnderlay = false;
              extraConfig = webhookRoute "reverse_proxy 127.0.0.1:${lib.toString cfg.port}";
            };
          };

          persistence.directories = [
            "/var/lib/nixbot"
            config.services.postgresql.dataDir
          ];

          meta.sites.${cfg.domain} = {
            title = "Nixbot";
            icon = "nixos";
            checkPath = "/health";
          };
        };
      }
    )
  ];
}
