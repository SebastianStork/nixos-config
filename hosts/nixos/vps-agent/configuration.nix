{ config, self, ... }:
{
  imports = [ self.nixosModules.server-profile ];

  system.stateVersion = "26.05";

  custom = {
    boot.loader.systemd-boot.enable = true;
    networking = {
      overlay = {
        address = "10.254.250.7";
        accessGroups = [ "agent" ];
      };
      underlay = {
        interface = "enp1s0";
        cidr = "167.235.73.246/32";
        isPublic = true;
        gateway = "172.31.1.1";
      };
    };

    services = {
      syncthing = {
        enable = true;
        inherit (config.services.hermes-agent) user group;
        dataDir = config.services.hermes-agent.stateDir;
        folders = [ "Vault" ];
      };

      hermes-agent = {
        enable = true;
        integrations.searxng.url = null;
        webapp = {
          enable = true;
          domain = "hermes.${config.networking.domain}";
        };
        doBackups = true;
      };
    };

    web-services.calibre-server = {
      enable = true;
      domain = "library.${config.networking.domain}";
      forwardAuth = true;
      allowLocalWrite = true;
      doBackups = true;
    };
  };
}
