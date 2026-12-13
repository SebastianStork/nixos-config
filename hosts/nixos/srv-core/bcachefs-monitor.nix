{ config, pkgs, ... }:
let
  directory = "/run/bcachefs-metrics";
in
{
  custom.services.alloy.collect.metrics.textfile.directories = [ directory ];

  users = {
    users.bcachefs-redundancy = {
      isSystemUser = true;
      group = config.users.groups.bcachefs-redundancy.name;
    };
    groups.bcachefs-redundancy = { };
  };

  systemd.services.bcachefs-redundancy = {
    description = "Measure remaining bcachefs redundancy";
    startAt = "*:0/5";
    unitConfig.RequiresMountsFor = "/persist";
    path = [
      config.boot.bcachefs.package
      pkgs.jq
    ];
    serviceConfig = {
      Type = "oneshot";
      User = "bcachefs-redundancy";
      RuntimeDirectory = "bcachefs-metrics";
      RuntimeDirectoryMode = "0755";
      RuntimeDirectoryPreserve = "yes";
      ProtectSystem = "strict";
      TimeoutStartSec = "30s";
    };
    script = ''
      report=$(bcachefs fs failure-domains --json /persist)

      at_risk=$(jq -er '
        if .separation_violated or any(.domains[]; .offline_devices > 0 and .degraded_bytes > 0) then
          1
        else
          0
        end
      ' <<< "$report")

      tmp=$(mktemp ${directory}/.redundancy.XXXXXX)
      trap 'rm -f "$tmp"' EXIT
      printf '%s\n' \
        '# HELP bcachefs_redundancy_lost Whether a further member failure can make data unavailable.' \
        '# TYPE bcachefs_redundancy_lost gauge' \
        "bcachefs_redundancy_lost $at_risk" > "$tmp"
      chmod 0644 "$tmp"
      mv -f "$tmp" ${directory}/redundancy.prom
    '';
    postStop = ''
      if [ "$SERVICE_RESULT" != success ]; then
        rm -f ${directory}/redundancy.prom
      fi
    '';
  };
}
