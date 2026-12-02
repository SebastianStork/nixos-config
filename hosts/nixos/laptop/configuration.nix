{ self, ... }:
{
  imports = [ self.nixosModules.workstation-profile ];

  system.stateVersion = "24.11";

  custom = {
    boot.loader.systemd-boot.enable = true;

    networking = {
      overlay.address = "10.254.250.3";
      underlay = {
        interface = "wlan0";
        useDhcp = true;
        isRoaming = true;
        wireless.enable = true;
      };
    };

    services = {
      bluetooth.enable = true;

      forgejo-runner = {
        enable = true;
        forgejoUrl = "https://codeberg.org";
        runnerUuid = "8d327c25-9199-4795-bc13-9038bebe85e1";
        maxConcurrentJobs = 2;
      };
    };

    programs.docker.enable = true;
  };
}
