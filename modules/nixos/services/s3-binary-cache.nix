{
  config,
  self,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.custom.services.s3-binary-cache;
in
{
  options.custom.services.s3-binary-cache = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = lib.singleton {
        assertion = config.custom.services.garage.enable;
        message = self.lib.mkInvalidConfigMessage "S3-Binary-Cache on ${config.networking.hostName}" "Garage must be enabled";
      };

      sops.secrets = {
        "s3-binary-cache/key-id".owner = config.users.users.garage.name;
        "s3-binary-cache/secret-key".owner = config.users.users.garage.name;
      };

      systemd.services.garage = {
        path = [
          config.services.garage.package
          pkgs.awscli2
        ];
        postStart =
          let
            cacheInfoPath = pkgs.writeText "nix-cache-info" "StoreDir: /nix/store";
          in
          ''
            while ! garage status >/dev/null 2>&1; do sleep 1; done

            key_id="$(cat ${config.sops.secrets."s3-binary-cache/key-id".path})"
            secret_key="$(cat ${config.sops.secrets."s3-binary-cache/secret-key".path})"
            key_name="binary-cache-key"

            if ! garage key info "$key_id" >/dev/null 2>&1; then
              garage key import "$key_id" "$secret_key" -n "$key_name" --yes
            fi

            if ! garage bucket info "${cfg.domain}" >/dev/null 2>&1; then
              garage bucket create "${cfg.domain}"
            fi

            garage bucket allow "${cfg.domain}" --read --write --key "$key_id"

            garage bucket website "${cfg.domain}" --allow

            (
              export AWS_ACCESS_KEY_ID="$key_id"
              export AWS_SECRET_ACCESS_KEY="$secret_key"
              export AWS_ENDPOINT_URL_S3=${lib.escapeShellArg "http://${config.services.garage.settings.s3_api.api_bind_addr}"}
              export AWS_DEFAULT_REGION=${lib.escapeShellArg config.services.garage.settings.s3_api.s3_region}

              aws s3 cp ${cacheInfoPath} ${lib.escapeShellArg "s3://${cfg.domain}/nix-cache-info"} \
                --content-type text/plain --only-show-errors
            )
          '';
      };

      custom = {
        services.caddy.virtualHosts.${cfg.domain} = {
          inherit (config.custom.services.garage.web) port;
          allowedGroups = [
            "client"
            "server"
            "agent"
          ];
        };

        meta.sites.${cfg.domain} = {
          title = "S3 Binary Cache";
          icon = "nixos";
          path = "/nix-cache-info";
        };
      };
    })
  ];
}
