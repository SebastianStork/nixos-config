{
  inputs,
  self,
  ...
}:
{
  imports = [ (import ../common.nix ./.) ];

  defaults.nix.settings.experimental-features = [ "nix-command" ];

  nodes = {
    server = {
      custom = {
        networking = {
          overlay = {
            address = "10.254.250.2";
            isLighthouse = true;
            role = "server";
          };
          underlay = {
            cidr = "192.168.0.2/16";
            isPublic = true;
          };
        };
        services = {
          nh-deployment.enable = true;
          sshd.enable = true;
        };
      };

      boot.loader = {
        grub.enable = false;
        generationsDir.enable = true;
      };
      system.switch.enable = true;
    };

    client1 =
      { nodes, pkgs, ... }:
      {
        imports = [ inputs.home-manager.nixosModules.home-manager ];
        custom.networking = {
          overlay = {
            address = "10.254.250.3";
            role = "client";
          };
          underlay.cidr = "192.168.0.3/16";
        };

        environment.systemPackages = [ pkgs.nh ];
        virtualisation.additionalPaths = [ nodes.server.system.build.toplevel ];

        home-manager = {
          extraSpecialArgs = { inherit self; };
          users.seb = {
            imports = [ "${self}/modules/home/programs/ssh.nix" ];
            home.stateVersion = "26.05";
            custom.programs.ssh.deploy = {
              enable = true;
              publicKeyFile = ./keys/client1/ssh.pub;
            };
          };
        };
      };
  };

  testScript =
    { nodes, ... }:
    let
      address = nodes.server.custom.networking.overlay.address;
      closure = nodes.server.system.build.toplevel;
    in
    ''
      import datetime
      from shlex import quote

      def as_seb(command):
          return "runuser --login seb -c " + quote(command)

      with subtest("Overlay readiness"):
          server.start()
          server.wait_for_unit("${nodes.server.custom.networking.overlay.systemdUnit}")
          client1.start()
          client1.wait_for_unit("${nodes.client1.custom.networking.overlay.systemdUnit}")

      with subtest("Deployment SSH readiness"):
          server.wait_for_unit("sshd.service")
          client1.wait_for_unit("home-manager-seb.service")
          client1.succeed("install -o seb -g users -m0600 ${./keys/client1/ssh} /home/seb/.ssh/id_ed25519_deploy")
          client1.wait_until_succeeds(
              as_seb("timeout 10 ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new deploy@${address} true"),
              timeout=datetime.timedelta(seconds=60),
          )

      for action in ("test", "switch", "boot"):
          with subtest(f"Remote {action}"):
              client1.succeed(as_seb(
                  f"nh os {action} ${closure} --hostname server --target-host deploy@${address} "
                  "--elevation-strategy passwordless --diff never"
              ))
    '';
}
