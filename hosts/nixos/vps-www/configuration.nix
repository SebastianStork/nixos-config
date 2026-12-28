{ self, ... }:
{
  imports = [ self.nixosModules.server-profile ];

  system.stateVersion = "25.11";

  nix.settings = {
    min-free = 6 * self.lib.GiB;
    max-free = 8 * self.lib.GiB;
  };

  custom = {
    boot.loader.systemd-boot.enable = true;

    networking = {
      overlay.address = "10.254.250.4";
      underlay = {
        interface = "enp1s0";
        cidr = "188.34.160.80/32";
        isPublic = true;
        gateway = "172.31.1.1";
      };
    };

    services = {
      public-nameserver = {
        enable = true;
        publicHostName = "ns2";
        zones = [
          "sprouted.cloud"
          "web.sstork.dev"
        ];
      };

      nixbot.webhookIngress = {
        enable = true;
        domain = "nixbot-hooks.web.sstork.dev";
      };

      forgejo-runner = {
        enable = true;
        forgejoUrl = "https://codeberg.org";
        runnerUuid = "848c183e-6f27-40cc-9088-a47bacab737c";
        maxConcurrentJobs = 2;
      };

      renovate = {
        enable = true;
        forgejoUrl = "https://codeberg.org";
      };

      caddy.virtualHosts."git.sstork.dev".extraConfig = ''
        redir https://git.web.sstork.dev{uri} permanent
      '';

      university-auth = {
        enable = true;
        domain = "auth.sprouted.cloud";
      };
    };

    web-services = {
      forgejo = {
        enable = true;
        domain = "git.web.sstork.dev";
        doBackups = true;
        ssh.enable = true;
      };

      sprouted-portal = {
        enable = true;
        domain = "sprouted.cloud";
      };

      outline = {
        enable = true;
        domain = "wiki.sprouted.cloud";
        doBackups = true;
      };

      outline-to-anki = {
        enable = true;
        domain = "anki-decks.sprouted.cloud";
        forwardAuth = true;
      };

      it-tools = {
        enable = true;
        domain = "it-tools.sprouted.cloud";
      };

      networking-toolbox = {
        enable = true;
        domain = "net-tools.sprouted.cloud";
      };

      bentopdf = {
        enable = true;
        domain = "pdf.sprouted.cloud";
      };

      privatebin = {
        enable = true;
        domain = "pastebin.sprouted.cloud";
        branding.name = "SproutedBin";
      };
    };
  };
}
