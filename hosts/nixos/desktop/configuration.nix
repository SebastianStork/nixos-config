{ self, ... }:
{
  imports = [ self.nixosModules.workstation-profile ];

  system.stateVersion = "23.11";

  custom = {
    boot.loader.systemd-boot.enable = true;

    networking = {
      overlay.address = "10.254.250.1";
      underlay = {
        interface = "enp6s0";
        useDhcp = true;
      };
    };

    services = {
      bluetooth = {
        enable = true;
        powerOnBoot = true;
      };

      forgejo-runner = {
        enable = true;
        forgejoUrl = "https://codeberg.org";
        runnerUuid = "78555543-6184-4597-9d83-265d2e2c3400";
        maxConcurrentJobs = 4;
      };
    };

    programs = {
      docker.enable = true;
      steam.enable = true;
    };
  };

  services.foldingathome = {
    enable = true;
    user = "SebastianStork";
    daemonNiceLevel = 19;
  };
}
