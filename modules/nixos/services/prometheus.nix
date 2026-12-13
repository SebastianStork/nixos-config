{
  config,
  pkgs,
  lib,
  allHosts,
  ...
}:
let
  cfg = config.custom.services.prometheus;
in
{
  options.custom.services.prometheus = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 9090;
    };
    storageRetentionSize = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "2GB";
    };
  };

  config = lib.mkIf cfg.enable {
    services = {
      prometheus = {
        enable = true;
        stateDir = "prometheus";

        listenAddress = "0.0.0.0";
        inherit (cfg) port;
        webExternalUrl = "https://${cfg.domain}";

        extraFlags = [
          "--web.enable-remote-write-receiver"
          "--storage.tsdb.retention.size=${cfg.storageRetentionSize}"
        ];
        globalConfig = {
          scrape_interval = "30s";
          external_labels.monitor = "global";
        };

        alertmanagers = lib.singleton {
          scheme = "https";
          static_configs = lib.singleton {
            targets =
              allHosts
              |> lib.attrValues
              |> lib.map (host: host.config.custom.services.alertmanager)
              |> lib.filter (alertmanager: alertmanager.enable)
              |> lib.map (alertmanager: alertmanager.domain);
          };
        };

        scrapeConfigs = [
          {
            job_name = "prometheus";
            static_configs =
              allHosts
              |> lib.attrValues
              |> lib.filter (host: host.config.custom.services.prometheus.enable)
              |> lib.map (host: {
                targets = lib.singleton host.config.custom.services.prometheus.domain;
                labels.instance = host.config.networking.hostName;
              });
          }
          {
            job_name = "alertmanager";
            static_configs =
              allHosts
              |> lib.attrValues
              |> lib.filter (host: host.config.custom.services.alertmanager.enable)
              |> lib.map (host: {
                targets = lib.singleton host.config.custom.services.alertmanager.domain;
                labels.instance = host.config.networking.hostName;
              });
          }
        ];

        ruleFiles =
          {
            groups = lib.singleton {
              name = "Rules";
              rules = [
                {
                  alert = "InstanceDown";
                  expr =
                    allHosts
                    |> lib.attrValues
                    |> lib.filter (host: host.config.custom.services.alloy.enable)
                    |> lib.filter (host: host.config.custom.networking.overlay.role == "server")
                    |> lib.map (host: host.config.networking.hostName)
                    |> lib.map (hostName: ''absent_over_time(up{instance="${hostName}", job="node"}[5m])'')
                    |> lib.concatStringsSep " or ";
                  annotations = {
                    summary = "Host {{ $labels.instance }} is down";
                    summary_resolved = "Host {{ $labels.instance }} is up again";
                    description = "Prometheus has not received node metrics from {{ $labels.instance }} for 5 minutes.";
                    description_resolved = "Prometheus is receiving node metrics from {{ $labels.instance }} again.";
                  };
                }
                {
                  alert = "ServiceDown";
                  expr = ''up{job=~"prometheus|alertmanager"} == 0'';
                  for = "5m";
                  annotations = {
                    summary = "Service {{ $labels.job | title }} on {{ $labels.instance }} is down";
                    summary_resolved = "Service {{ $labels.job | title }} on {{ $labels.instance }} is up again";
                    description = "Prometheus has not received scrape data for 5 minutes.";
                    description_resolved = "Prometheus is receiving scrape data again.";
                  };
                }
                {
                  alert = "HostOOMKillDetected";
                  expr = ''increase(node_vmstat_oom_kill{job="node"}[30m]) > 0'';
                  annotations = {
                    summary = "OOM kill detected on {{ $labels.instance }}";
                    summary_resolved = "No recent OOM kills on {{ $labels.instance }}";
                    description = "The kernel OOM killer terminated at least one process within the last 30 minutes.";
                    description_resolved = "No kernel OOM kills have been detected within the last 30 minutes.";
                  };
                }
                {
                  alert = "SystemdUnitFailed";
                  expr = ''node_systemd_unit_state{job="node", state="failed", name!="nixos-rebuild.service"} == 1'';
                  for = "5m";
                  annotations = {
                    summary = "Systemd unit {{ $labels.name }} on {{ $labels.instance }} has failed";
                    summary_resolved = "Systemd unit {{ $labels.name }} on {{ $labels.instance }} has recovered";
                    description = "The systemd unit has remained in the failed state for 5 minutes.";
                    description_resolved = "The systemd unit has left the failed state.";
                  };
                }
                {
                  alert = "NixStoreLowHeadroom";
                  expr =
                    allHosts
                    |> lib.attrValues
                    |> lib.filter (host: host.config.custom.services.alloy.enable)
                    |> lib.filter (host: host.config.fileSystems |> lib.hasAttr "/nix")
                    |> lib.map (
                      host:
                      ''node_filesystem_avail_bytes{job="node", instance="${host.config.networking.hostName}", mountpoint="/nix"} < ${toString host.config.nix.settings.min-free}''
                    )
                    |> lib.concatStringsSep " or ";
                  for = "10m";
                  annotations = {
                    summary = "Nix store headroom on {{ $labels.instance }} is low";
                    summary_resolved = "Nix store headroom on {{ $labels.instance }} has recovered";
                    description = "Available space on /nix has remained below the configured min-free threshold for 10 minutes. Automatic garbage collection may be unable to reclaim enough space.";
                    description_resolved = "Available space on /nix has returned above the configured min-free threshold.";
                  };
                }
                {
                  alert = "RootTmpfsLowHeadroom";
                  expr = ''
                    node_filesystem_avail_bytes{job="node", mountpoint="/", fstype="tmpfs"}
                      < node_filesystem_size_bytes{job="node", mountpoint="/", fstype="tmpfs"} * 0.25
                    or node_filesystem_avail_bytes{job="node", mountpoint="/", fstype="tmpfs"} < 512 * 1024 * 1024
                  '';
                  for = "5m";
                  annotations = {
                    summary = "Root tmpfs on {{ $labels.instance }} is low on space";
                    summary_resolved = "Root tmpfs on {{ $labels.instance }} is no longer low on space";
                    description = "Only {{ humanize1024 $value }}B available on /. Run `sudo du -xhd1 /` on {{ $labels.instance }} to identify large directories on the root filesystem.";
                    description_resolved = "Available space on / is at least 25% and at least 512 MiB.";
                  };
                }
                {
                  alert = "BcachefsRedundancyLost";
                  expr = "bcachefs_redundancy_lost == 1";
                  for = "30m";
                  annotations = {
                    summary = "Reduced bcachefs redundancy on {{ $labels.instance }}";
                    summary_resolved = "Redundancy alert cleared on {{ $labels.instance }}";
                    description = "Some data may not survive another drive failure. Run `bcachefs fs failure-domains` and `bcachefs fs usage` on the monitored filesystem.";
                  };
                }
                {
                  alert = "PersistVolumeNearlyFull";
                  expr = ''100 * (1 - node_filesystem_avail_bytes{job="node", mountpoint="/persist"} / node_filesystem_size_bytes{job="node", mountpoint="/persist"}) > 90'';
                  for = "10m";
                  annotations = {
                    summary = "/persist on {{ $labels.instance }} is over 90% full";
                    summary_resolved = "/persist on {{ $labels.instance }} is below 90% full again";
                    description = ''The /persist volume on {{ $labels.instance }} has been above 90% usage for 10 minutes (currently {{ printf "%.1f" $value }}%).'';
                    description_resolved = ''The /persist volume on {{ $labels.instance }} is back below 90% usage (currently {{ printf "%.1f" $value }}%).'';
                  };
                }
              ];
            };
          }
          |> lib.strings.toJSON
          |> pkgs.writeText "prometheus-rules"
          |> lib.toString
          |> lib.singleton;
      };

      nebula.networks.mesh.firewall.inbound =
        [
          "client"
          "server"
          "agent"
        ]
        |> lib.map (group: {
          inherit (cfg) port;
          proto = "tcp";
          inherit group;
        });
    };

    custom = {
      services.caddy.virtualHosts.${cfg.domain} = {
        inherit (cfg) port;
        allowedGroups = [
          "client"
          "server"
        ];
      };

      persistence.directories = [ "/var/lib/${config.services.prometheus.stateDir}" ];

      meta.sites.${cfg.domain} = {
        title = "Prometheus";
        icon = "prometheus";
      };
    };
  };
}
