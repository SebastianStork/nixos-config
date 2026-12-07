{
  config,
  lib,
  pkgs,
  self,
  allHosts,
  ...
}:
let
  cfg = config.custom.services.nh-deployment;
  user = "deploy";
in
{
  options.custom.services.nh-deployment.enable = lib.mkEnableOption "";

  config = lib.mkIf cfg.enable {
    assertions = lib.singleton {
      assertion = config.custom.services.sshd.enable;
      message = self.lib.mkInvalidConfigMessage "nh deployment" "the SSH service must be enabled";
    };

    environment.systemPackages = [ pkgs.dix ];

    custom.services.sshd.additionalAllowedUsers = [ user ];

    services.openssh.extraConfig = lib.mkAfter ''
      Match User ${user}
        DisableForwarding yes
        PermitTTY no
    '';

    users = {
      users.${user} = {
        isSystemUser = true;
        group = user;
        useDefaultShell = true;
        openssh.authorizedKeys.keyFiles =
          allHosts
          |> lib.attrValues
          |> lib.filter (host: host.config |> lib.hasAttr "home-manager")
          |> lib.map (host: host.config.home-manager.users.seb.custom.programs.ssh.deploy)
          |> lib.filter (deploy: deploy.enable)
          |> lib.map (deploy: deploy.publicKeyFile);
      };
      groups.${user} = { };
    };

    nix.settings = {
      allowed-users = [ user ];
      trusted-users = [ user ];
    };

    security.sudo.extraRules =
      let
        closureRegex = "/nix/store/[0123456789abcdfghijklmnpqrsvwxyz]{32}-nixos-system-${lib.escapeRegex config.networking.hostName}-[A-Za-z0-9._+-]+";
        systemdRunArgs = "-E LOCALE_ARCHIVE -E NIXOS_INSTALL_BOOTLOADER -E NIXOS_NO_CHECK --collect --no-ask-password --quiet '--service-type=exec' '--unit=nixos-rebuild-switch-to-configuration' --wait --verbose '--output=cat'";
        activationRule = action: {
          command = "/run/current-system/sw/bin/sh ^-c if test -d /run/systemd/system; then systemd-run ${systemdRunArgs} ${closureRegex}/bin/switch-to-configuration ${action}; else ${closureRegex}/bin/switch-to-configuration ${action}; fi$";
          options = [ "NOPASSWD" ];
        };
        actions = [
          "test"
          "switch"
          "boot"
        ];
      in
      lib.singleton {
        users = [ user ];
        runAs = "root";
        commands = [
          {
            command = "/run/current-system/sw/bin/nix-env ^--profile /nix/var/nix/profiles/system --set ${closureRegex}$";
            options = [ "NOPASSWD" ];
          }
        ]
        ++ (actions |> lib.map activationRule);
      };
  };
}
