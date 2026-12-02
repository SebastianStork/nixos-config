{ lib, ... }:
{
  imports = [ (import ../common.nix ./.) ];

  defaults =
    { config, ... }:
    {
      users.users.seb.openssh.authorizedKeys.keyFiles = lib.mkIf config.custom.services.sshd.enable [
        ./keys/server/ssh.pub
        ./keys/client1/ssh.pub
        ./keys/client2/ssh.pub
      ];

      environment.etc."ssh-key" = lib.mkIf (lib.pathExists ./keys/${config.networking.hostName}/ssh) {
        source = ./keys/${config.networking.hostName}/ssh;
        mode = "0600";
      };
    };

  containers = {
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
          recursive-nameserver = {
            enable = true;
            serveAuthoritatively = true;
          };

          sshd.enable = true;
        };
      };
    };

    client1 =
      { pkgs, ... }:
      {
        custom.networking = {
          overlay = {
            address = "10.254.250.3";
            role = "client";
          };
          underlay.cidr = "192.168.0.3/16";
        };

        environment.systemPackages = [ pkgs.openssh ];
      };

    client2 = {
      custom = {
        networking = {
          overlay = {
            address = "10.254.250.4";
            role = "client";
          };
          underlay.cidr = "192.168.0.4/16";
        };

        services.sshd.enable = true;
      };
    };
  };

  testScript =
    { containers, ... }:
    let
      serverNetCfg = containers.server.custom.networking;
      client1NetCfg = containers.client1.custom.networking;
      client2NetCfg = containers.client2.custom.networking;

      ssh = "timeout 10 ssh -F /dev/null -i /etc/ssh-key -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null";
    in
    ''
      import datetime

      readiness_timeout = datetime.timedelta(seconds=30)
      ssh_login_timeout = datetime.timedelta(seconds=60)

      with subtest("Overlay readiness"):
        server.start()
        server.wait_for_unit("${serverNetCfg.overlay.systemdUnit}")
        client1.start()
        client1.wait_for_unit("${client1NetCfg.overlay.systemdUnit}")
        client2.start()
        client2.wait_for_unit("${client2NetCfg.overlay.systemdUnit}")

      with subtest("Overlay connectivity between nodes"):
        client1.succeed("ping -c 1 ${serverNetCfg.overlay.address}")
        client1.succeed("ping -c 1 ${client2NetCfg.overlay.address}")
        server.succeed("ping -c 1 ${client2NetCfg.overlay.address}")

      with subtest("DNS readiness"):
        server.wait_for_unit("unbound.service")
        server.wait_for_open_port(${lib.toString containers.server.custom.services.recursive-nameserver.port}, "${serverNetCfg.overlay.address}")

      with subtest("DNS resolution of FQDNs"):
        client1.wait_until_succeeds("getent ahostsv4 ${containers.server.networking.fqdn} | grep -q '${serverNetCfg.overlay.address}'", timeout=readiness_timeout)
        client1.wait_until_succeeds("getent ahostsv4 ${containers.client2.networking.fqdn} | grep -q '${client2NetCfg.overlay.address}'", timeout=readiness_timeout)
        server.wait_until_succeeds("getent ahostsv4 ${containers.client2.networking.fqdn} | grep -q '${client2NetCfg.overlay.address}'", timeout=readiness_timeout)

      with subtest("DNS resolution of unqualified hostnames"):
        client1.wait_until_succeeds("getent ahostsv4 server | grep -q '${serverNetCfg.overlay.address}'", timeout=readiness_timeout)
        client1.wait_until_succeeds("getent ahostsv4 client2 | grep -q '${client2NetCfg.overlay.address}'", timeout=readiness_timeout)
        server.wait_until_succeeds("getent ahostsv4 client2 | grep -q '${client2NetCfg.overlay.address}'", timeout=readiness_timeout)

      with subtest("SSH readiness"):
        server.wait_for_unit("sshd.service")
        client2.wait_for_unit("sshd.service")
        server.wait_for_open_port(22, "${serverNetCfg.overlay.address}")
        client2.wait_for_open_port(22, "${client2NetCfg.overlay.address}")
        client1.wait_until_succeeds("timeout 5 nc -z ${serverNetCfg.overlay.address} 22", timeout=readiness_timeout)
        client1.wait_until_succeeds("timeout 5 nc -z ${client2NetCfg.overlay.address} 22", timeout=readiness_timeout)

      with subtest("SSH access restricted by role"):
        client1.wait_until_succeeds("${ssh} seb@server 'echo Hello'", timeout=ssh_login_timeout)
        client1.wait_until_succeeds("${ssh} seb@client2 'echo Hello'", timeout=ssh_login_timeout)
        server.fail("${ssh} seb@client2 'echo Hello'")

      with subtest("SSH not reachable on underlay"):
        client1.fail("${ssh} seb@${serverNetCfg.underlay.address} 'echo Hello'")
    '';
}
