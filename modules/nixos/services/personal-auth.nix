{
  config,
  pkgs,
  lib,
  self,
  allHosts,
  ...
}:
let
  cfg = config.custom.services.personal-auth;
  instance = config.services.authelia.instances.main;
  dataDir = "/var/lib/authelia-main";

  oidcClients =
    allHosts
    |> lib.attrValues
    |> lib.concatMap (
      host:
      (self.lib.uncheckedHostConfig host).custom.services.personal-auth.oidcClients |> lib.attrValues
    );
in
{
  options.custom.services.personal-auth = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 9091;
    };
    user = {
      name = lib.mkOption {
        type = lib.types.nonEmptyStr;
      };
      displayName = lib.mkOption {
        type = lib.types.nonEmptyStr;
      };
      email = lib.mkOption {
        type = lib.types.nonEmptyStr;
      };
    };
    oidcClients = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              clientId = lib.mkOption {
                type = lib.types.nonEmptyStr;
                default = name;
              };
              clientName = lib.mkOption {
                type = lib.types.nonEmptyStr;
              };
              public = lib.mkEnableOption "";
              allowOfflineAccess = lib.mkEnableOption "";
              redirectUris = lib.mkOption {
                type = lib.types.nonEmptyListOf lib.types.nonEmptyStr;
              };
            };
          }
        )
      );
      default = { };
    };
  };

  config = lib.mkMerge [
    {
      custom.networking.overlay.accessGroups = lib.mkIf (cfg.oidcClients != { }) [
        "personal-auth-client"
      ];
    }

    (lib.mkIf cfg.enable (
      lib.mkMerge [
        {
          assertions = [
            {
              assertion = self.lib.isPrivateDomain cfg.domain;
              message = self.lib.mkInvalidConfigMessage "Personal authentication service" "domain must be private";
            }
            {
              assertion =
                lib.length (oidcClients |> lib.map (client: client.clientId) |> lib.unique)
                == lib.length oidcClients;
              message = self.lib.mkInvalidConfigMessage "Personal authentication service" "OIDC client IDs must be unique";
            }
          ];

          sops = {
            secrets = {
              "personal-auth/storage-encryption-key".restartUnits = [ "authelia-main.service" ];
              "personal-auth/password-hash".restartUnits = [ "authelia-main.service" ];
            };

            templates."authelia-users.yml" = {
              owner = instance.user;
              restartUnits = [ "authelia-main.service" ];
              file =
                {
                  users.${cfg.user.name} = {
                    disabled = false;
                    displayname = cfg.user.displayName;
                    password = config.sops.placeholder."personal-auth/password-hash";
                    inherit (cfg.user) email;
                  };
                }
                |> (pkgs.formats.yaml { }).generate "authelia-users.yml";
            };
          };

          services.authelia.instances.main = {
            enable = true;
            secrets = {
              manual = true;
              storageEncryptionKeyFile = config.sops.secrets."personal-auth/storage-encryption-key".path;
            };
            settings = {
              server.address = "tcp://127.0.0.1:${lib.toString cfg.port}/";
              log.level = "info";

              authentication_backend = {
                password_reset.disable = true;
                password_change.disable = true;
                file = {
                  path = config.sops.templates."authelia-users.yml".path;
                  watch = false;
                };
              };

              access_control.default_policy = "one_factor";

              session.cookies = lib.singleton {
                domain = config.networking.domain;
                authelia_url = "https://${cfg.domain}";
              };

              storage.local.path = "${dataDir}/db.sqlite3";
              notifier.filesystem.filename = "${dataDir}/notifications.txt";
            };
          };

          custom = {
            services.caddy.virtualHosts.${cfg.domain} = {
              extraConfig = ''
                @forwardAuth path /api/authz/forward-auth
                reverse_proxy @forwardAuth localhost:${lib.toString cfg.port} {
                  header_up X-Forwarded-Host {http.request.header.X-Forwarded-Host}
                }

                reverse_proxy localhost:${lib.toString cfg.port}
              '';
              allowedGroups = [
                "client"
                "personal-auth-client"
              ];
            };

            persistence.directories = [ dataDir ];

            meta.sites.${cfg.domain} = {
              title = "Personal Auth";
              icon = "authelia";
            };
          };
        }

        (lib.mkIf (oidcClients != [ ]) {
          sops.secrets = {
            "personal-auth/oidc-hmac-secret" = {
              owner = instance.user;
              restartUnits = [ "authelia-main.service" ];
            };
            "personal-auth/oidc-issuer-private-key" = {
              owner = instance.user;
              restartUnits = [ "authelia-main.service" ];
            };
          }
          // (
            oidcClients
            |> lib.filter (client: !client.public)
            |> lib.map (
              client:
              lib.nameValuePair "personal-auth/oidc-clients/${client.clientId}/client-secret-hash" {
                owner = instance.user;
                restartUnits = [ "authelia-main.service" ];
              }
            )
            |> lib.listToAttrs
          );

          services.authelia.instances.main = {
            secrets = {
              oidcHmacSecretFile = config.sops.secrets."personal-auth/oidc-hmac-secret".path;
              oidcIssuerPrivateKeyFile = config.sops.secrets."personal-auth/oidc-issuer-private-key".path;
            };
            settings.identity_providers.oidc.clients =
              oidcClients
              |> lib.map (
                client:
                {
                  client_id = client.clientId;
                  client_name = client.clientName;
                  inherit (client) public;
                  authorization_policy = "one_factor";
                  require_pkce = true;
                  pkce_challenge_method = "S256";
                  redirect_uris = client.redirectUris;
                  scopes = [
                    "openid"
                    "profile"
                    "email"
                  ]
                  ++ lib.optional client.allowOfflineAccess "offline_access";
                }
                // lib.optionalAttrs client.allowOfflineAccess {
                  grant_types = [
                    "authorization_code"
                    "refresh_token"
                  ];
                }
                // (
                  if client.public then
                    {
                      token_endpoint_auth_method = "none";
                    }
                  else
                    {
                      token_endpoint_auth_method = "client_secret_basic";
                      client_secret = ''{{ secret "${
                        config.sops.secrets."personal-auth/oidc-clients/${client.clientId}/client-secret-hash".path
                      }" }}'';
                    }
                )
              );
          };
        })
      ]
    ))
  ];
}
