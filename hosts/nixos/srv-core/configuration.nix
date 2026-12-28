{ config, self, ... }:
{
  imports = [ self.nixosModules.server-profile ];

  system.stateVersion = "25.11";

  custom = {
    boot.loader.grub.enable = true;

    networking = {
      overlay.address = "10.254.250.6";
      underlay = {
        interface = "enp2s0";
        cidr = "192.168.0.64/24";
        gateway = "192.168.0.1";
        trusted = true;
      };
    };

    services = {
      bluetooth = {
        enable = true;
        powerOnBoot = true;
      };

      blocking-nameserver = {
        enable = true;
        gui = {
          domain = "adguard.${config.networking.fqdn}";
          forwardAuth = true;
        };
      };
      recursive-nameserver = {
        enable = true;
        serveAuthoritatively = true;
      };

      personal-auth = {
        enable = true;
        domain = "auth.${config.networking.domain}";
        user = {
          name = "seb";
          displayName = "Sebastian";
          email = "seb@${config.networking.domain}";
        };
      };

      syncthing = {
        enable = true;
        isServer = true;
        gui = {
          domain = "syncthing.${config.networking.domain}";
          forwardAuth = true;
        };
        doBackups = true;
      };

      file-share.enable = true;

      prometheus.storageRetentionSize = "20GB";

      atuin-server = {
        enable = true;
        domain = "atuin.${config.networking.domain}";
      };

      garage = {
        enable = true;
        rootDomain = "s3.${config.networking.domain}";
      };

      s3-binary-cache = {
        enable = true;
        domain = "cache.${config.networking.domain}";
      };

      nixbot = {
        enable = true;
        domain = "nixbot.${config.networking.domain}";
        oauthClientId = "6b77c6bd-72fb-41c5-82aa-895ece581c34";
      };
    };

    web-services = {
      home-assistant = {
        enable = true;
        domain = "home-assistant.${config.networking.domain}";
        doBackups = true;
        zigbee2mqtt = {
          domain = "zigbee2mqtt.${config.networking.domain}";
          forwardAuth = true;
          serialPort = "/dev/serial/by-id/usb-SONOFF_SONOFF_Dongle_Plus_MG24_a4a438312275f011a1f0a12f1045c30f-if00-port0";
        };
      };

      radicale = {
        enable = true;
        domain = "dav.${config.networking.domain}";
        doBackups = true;
        allowHermes = true;
      };

      actualbudget = {
        enable = true;
        domain = "budget.${config.networking.domain}";
        doBackups = true;
        oidc.enable = true;
      };

      karakeep = {
        enable = true;
        domain = "bookmarks.${config.networking.domain}";
        doBackups = true;
      };

      freshrss = {
        enable = true;
        domain = "rss.${config.networking.domain}";
        doBackups = true;
      };

      grafana = {
        enable = true;
        domain = "grafana.${config.networking.domain}";
      };

      homelab-dashboard = {
        enable = true;
        domain = "home.${config.networking.domain}";
      };

      scrutiny = {
        enable = true;
        domain = "scrutiny.${config.networking.domain}";
      };

      librespeed.frontend = {
        enable = true;
        domain = "speedtest.${config.networking.domain}";
      };
    };
  };

  services.nixbot = {
    evalWorkerCount = 1;
    evalMaxMemorySize = 3072;
  };
}
