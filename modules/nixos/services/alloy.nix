{
  config,
  self,
  lib,
  allHosts,
  ...
}:
let
  cfg = config.custom.services.alloy;
in
{
  options.custom.services.alloy = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 12345;
    };
    collect.metrics = {
      system.enable = lib.mkEnableOption "" // {
        default = true;
      };
      caddy.enable = lib.mkEnableOption "" // {
        default = config.services.caddy.enable;
      };
      ncro.enable = lib.mkEnableOption "" // {
        default = config.services.ncro.enable;
      };
      textfile = {
        enable = lib.mkEnableOption "" // {
          default = cfg.collect.metrics.textfile.directories != [ ];
        };
        directories = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions =
      [
        "caddy"
        "ncro"
      ]
      |> lib.map (name: {
        assertion = cfg.collect.metrics.${name}.enable -> config.services.${name}.enable;
        message = self.lib.mkInvalidConfigMessage "Alloy metric collection for `${name}`" "the `${name}` service is not enabled";
      });

    services.alloy = {
      enable = true;
      extraFlags = [
        "--server.http.listen-addr=localhost:${lib.toString cfg.port}"
        "--disable-reporting"
      ];
    };

    systemd.services.alloy = {
      wants = [ "network-online.target" ];
      after = [
        "network-online.target"
        config.custom.networking.overlay.systemdUnit
      ];
    };

    environment.etc =
      let
        prometheusEndpoints =
          allHosts
          |> lib.attrValues
          |> lib.map (host: host.config.custom.services.prometheus)
          |> lib.filter (prometheus: prometheus.enable)
          |> lib.map (prometheus: "http://${prometheus.domain}:${lib.toString prometheus.port}/api/v1/write");
      in
      {
        "alloy/prometheus-endpoint.alloy" = {
          enable = cfg.collect.metrics |> lib.attrValues |> lib.any (metric: metric.enable);
          text =
            prometheusEndpoints
            |> lib.map (url: ''
              endpoint {
                url = "${url}"
              }
            '')
            |> lib.concatLines
            |> (endpoints: ''
              prometheus.remote_write "default" {
                ${endpoints}
              }
            '');
        };
        "alloy/system-metrics.alloy" = {
          enable = cfg.collect.metrics.system.enable;
          text = ''
            prometheus.exporter.unix "default" {
              enable_collectors = ["systemd", "processes"]
            }

            discovery.relabel "node_exporter" {
              targets = prometheus.exporter.unix.default.targets
              rule {
                target_label = "job"
                replacement = "node"
              }
            }

            prometheus.scrape "node_exporter" {
              targets = discovery.relabel.node_exporter.output
              forward_to = [prometheus.remote_write.default.receiver]
              scrape_interval = "15s"
            }
          '';
        };
        "alloy/textfile-metrics.alloy" = {
          enable = cfg.collect.metrics.textfile.enable;
          text =
            cfg.collect.metrics.textfile.directories
            |> lib.unique
            |> lib.imap0 (
              index: directory:
              let
                component = "textfile_${toString index}";
              in
              ''
                prometheus.exporter.unix "${component}" {
                  set_collectors = ["textfile"]
                  textfile {
                    directory = "${directory}"
                  }
                }

                discovery.relabel "${component}" {
                  targets = prometheus.exporter.unix.${component}.targets
                  rule {
                    target_label = "job"
                    replacement = "node-textfile:${directory}"
                  }
                }

                prometheus.scrape "${component}" {
                  targets = discovery.relabel.${component}.output
                  forward_to = [prometheus.remote_write.default.receiver]
                  scrape_interval = "30s"
                }
              ''
            )
            |> lib.concatLines;
        };
        "alloy/caddy-metrics.alloy" = {
          enable = cfg.collect.metrics.caddy.enable;
          text = ''
            prometheus.scrape "caddy" {
              targets = [{
                __address__ = "localhost:${lib.toString config.custom.services.caddy.metricsPort}",
                job = "caddy",
                instance = constants.hostname,
              }]
              forward_to = [prometheus.remote_write.default.receiver]
              scrape_interval = "30s"
            }
          '';
        };
        "alloy/ncro-metrics.alloy" = {
          enable = cfg.collect.metrics.ncro.enable;
          text = ''
            prometheus.scrape "ncro" {
              targets = [{
                __address__ = "localhost:${lib.toString config.custom.services.binary-cache-router.port}",
                job = "ncro",
                instance = constants.hostname,
              }]
              forward_to = [prometheus.remote_write.default.receiver]
              scrape_interval = "30s"
            }
          '';
        };
      };

    custom = {
      services.caddy.virtualHosts.${cfg.domain} = lib.mkIf (cfg.domain != null) {
        inherit (cfg) port;
        allowedGroups = [ "client" ];
      };

      meta.sites.${cfg.domain} = lib.mkIf (cfg.domain != null) {
        title = "Alloy";
        icon = "grafana-alloy";
      };
    };
  };
}
