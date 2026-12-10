{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.custom.services.nixos-reconcile;
in
{
  options.custom.services.nixos-reconcile = {
    enable = lib.mkEnableOption "";
    rebootOnUnitChange = lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [ ];
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.nixos-reconcile =
      let
        backupUnits =
          config.custom.services.restic.backups
          |> lib.attrValues
          |> lib.filter (backup: backup.enable)
          |> lib.map (backup: "restic-backups-${backup.name}.service");

        rebootLinks = [
          "initrd"
          "kernel"
          "kernel-modules"
        ]
        ++ (cfg.rebootOnUnitChange |> lib.map (unit: "etc/systemd/system/${unit}"));
      in
      {
        description = "Reconcile the system with its deployment target";
        requires = backupUnits;
        after = backupUnits ++ [ "network-online.target" ];
        wants = [ "network-online.target" ];
        restartIfChanged = false;
        path = [
          pkgs.coreutils
          pkgs.nh
          pkgs.nix
          pkgs.systemd
        ];
        serviceConfig.Type = "oneshot";
        script = ''
          IFS= read -r closure < ${config.custom.services.deploy-webhook.deploymentTargetFile}
          nix build --no-link --max-jobs 0 --builders "" "$closure"

          mode=switch
          for link in ${lib.escapeShellArgs rebootLinks}; do
            booted="$(readlink "/run/booted-system/$link" || true)"
            target="$(readlink "$closure/$link" || true)"
            if [[ "$booted" != "$target" ]]; then
              mode=boot
              break
            fi
          done

          nh os "$mode" \
            --bypass-root-check \
            --diff never \
            --no-nom \
            --show-activation-logs \
            "$closure"

          if [[ "$mode" == boot ]]; then
            shutdown --reboot +1
          fi
        '';
      };

    systemd.timers.nixos-reconcile = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "03:00";
        RandomizedDelaySec = "1h";
        FixedRandomDelay = true;
        Persistent = false;
      };
    };
  };
}
