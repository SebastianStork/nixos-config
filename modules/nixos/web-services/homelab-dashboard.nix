{
  config,
  self,
  lib,
  allHosts,
  ...
}:
let
  cfg = config.custom.web-services.homelab-dashboard;

  deploymentStateDomain = fqdn: "deployment-state.webhook.${fqdn}";

  privateSiteDomains =
    config.custom.meta.sites
    |> lib.attrValues
    |> lib.map (site: site.domain)
    |> lib.filter self.lib.isPrivateDomain
    |> lib.unique;

  dashboardAccessibleDomains =
    privateSiteDomains
    ++ lib.optional config.custom.services.deploy-webhook.enable (
      deploymentStateDomain config.networking.fqdn
    );

  toGlanceSite = site: {
    inherit (site) title url;
    icon = "sh:${site.icon}";
    check-url = if site.checkPath == null then site.url else "https://${site.domain}${site.checkPath}";
  };

  perHostSites =
    allHosts
    |> lib.attrValues
    |> lib.concatMap (
      host:
      host.config.custom.meta.sites
      |> lib.attrValues
      |> lib.filter (site: site.domain |> lib.hasSuffix host.config.networking.fqdn)
      |> lib.map (site: site // { title = "[${host.config.networking.hostName}] ${site.title}"; })
    )
    |> lib.sort (a: b: a.title < b.title);

  perHostSitesWidget = {
    type = "monitor";
    cache = "1m";
    title = "Per-Host Services";
    style = "compact";
    sites = perHostSites |> lib.map toGlanceSite;
  };

  perHostDomains = perHostSites |> lib.map (site: site.domain);

  applicationSitesWidgets =
    allHosts
    |> lib.attrValues
    |> lib.concatMap (host: host.config.custom.meta.sites |> lib.attrValues)
    |> lib.filter (site: !lib.elem site.domain perHostDomains)
    |> lib.groupBy (
      site:
      site.domain |> self.lib.isPrivateDomain |> (isPrivate: if isPrivate then "Private" else "Public")
    )
    |> lib.mapAttrsToList (
      name: value: {
        type = "monitor";
        cache = "1m";
        title = "${name} Services";
        sites = value |> lib.sort (a: b: a.title < b.title) |> lib.map toGlanceSite;
      }
    );

  nixosRepoUrl = "https://codeberg.org/SebastianStork/nixos-config";

  workflowFiles =
    "${self}/.forgejo/workflows"
    |> lib.readDir
    |> lib.attrNames
    |> lib.filter (file: file |> lib.hasSuffix ".yml")
    |> lib.filter (file: !(file |> lib.hasPrefix "_"));

  mkWorkflowBadge =
    workflowFile:
    let
      workflowName = workflowFile |> lib.removeSuffix ".yml";
      workflowBadge = "${nixosRepoUrl}/badges/workflows/${workflowFile}/badge.svg?label=${workflowName}";
      workflowLink = "${nixosRepoUrl}/actions?workflow=${workflowFile}";
    in
    ''
      <a class="block" href="${workflowLink}" target="_blank" rel="noopener noreferrer">
        <img
          class="block"
          src="${workflowBadge}"
          alt="${workflowName} workflow status"
        />
      </a>
    '';

  workflowBadges = workflowFiles |> lib.map mkWorkflowBadge |> lib.concatLines;

  repositoryBadges = ''
    <a class="block" href="${nixosRepoUrl}/issues" target="_blank" rel="noopener noreferrer">
      <img
        class="block"
        src="${nixosRepoUrl}/badges/issues/open.svg?label=issues"
        alt="Open issues"
      />
    </a>
    <a class="block" href="${nixosRepoUrl}/pulls" target="_blank" rel="noopener noreferrer">
      <img
        class="block"
        src="${nixosRepoUrl}/badges/pulls/open.svg?label=pull requests"
        alt="Open pull requests"
      />
    </a>
  '';

  statusBadgeWidget = {
    type = "custom-api";
    title = "nixos-config";
    title-url = nixosRepoUrl;
    template = ''
      <div class="flex flex-wrap gap-10">
        ${repositoryBadges}
        ${workflowBadges}
      </div>
    '';
  };

  statusHosts =
    allHosts
    |> lib.attrValues
    |> lib.filter (
      host:
      host.config.custom.services.alertmanager.enable || host.config.custom.services.deploy-webhook.enable
    )
    |> lib.sort (a: b: a.config.networking.hostName < b.config.networking.hostName);

  hostStatusWidget = {
    type = "custom-api";
    title = "Hosts";
    cache = "1m";
    subrequests =
      statusHosts
      |> lib.concatMap (
        host:
        let
          hostName = host.config.networking.hostName;
          alertmanager = host.config.custom.services.alertmanager;
          deployWebhook = host.config.custom.services.deploy-webhook;
        in
        lib.optional deployWebhook.enable (
          lib.nameValuePair "deployment-${hostName}" {
            url = "https://${deploymentStateDomain host.config.networking.fqdn}/";
          }
        )
        ++ lib.optional alertmanager.enable (
          lib.nameValuePair "alerts-${hostName}" {
            url = "https://${alertmanager.domain}/api/v2/alerts";
            parameters = {
              active = "true";
              silenced = "false";
              inhibited = "false";
            };
          }
        )
      )
      |> lib.listToAttrs;
    template = ''
      <ul class="list list-gap-10">
        ${
          statusHosts
          |> lib.map (
            host:
            let
              hostName = host.config.networking.hostName;
              alertmanager = host.config.custom.services.alertmanager;
              deployWebhook = host.config.custom.services.deploy-webhook;
              alertmanagerUrl = "https://${alertmanager.domain}";
            in
            ''
              <li class="flex justify-between items-center gap-10">
                <span class="color-highlight">${hostName}</span>
                <ul class="list-horizontal-text">
                  ${lib.optionalString deployWebhook.enable ''
                    {{ $deployment := .Subrequest "deployment-${hostName}" }}
                    {{ $state := $deployment.JSON.String "state" }}
                    <li>
                      {{ if ne $deployment.Response.StatusCode 200 }}
                        <span class="color-subdue">Unavailable</span>
                      {{ else if eq $state "current" }}
                        <span class="color-positive">Current</span>
                      {{ else if eq $state "drifted" }}
                        <span class="color-negative">Drifted</span>
                      {{ else if eq $state "deferred" }}
                        <span class="color-primary">Deferred</span>
                      {{ else }}
                        <span class="color-subdue">Unknown</span>
                      {{ end }}
                    </li>
                  ''}
                  ${lib.optionalString alertmanager.enable ''
                    {{ $alerts := .Subrequest "alerts-${hostName}" }}
                    {{ $count := len ($alerts.JSON.Array "") }}
                    <li>
                      {{ if ne $alerts.Response.StatusCode 200 }}
                        <span class="color-subdue">Alerts unavailable</span>
                      {{ else if eq $count 0 }}
                        <a class="color-positive" href="${alertmanagerUrl}/#/alerts" target="_blank" rel="noopener noreferrer">0 alerts</a>
                      {{ else }}
                        <a class="color-negative" href="${alertmanagerUrl}/#/alerts" target="_blank" rel="noopener noreferrer">{{ $count }} alerts</a>
                      {{ end }}
                    </li>
                  ''}
                </ul>
              </li>
            ''
          )
          |> lib.concatLines
        }
      </ul>
    '';
  };

  dnsWidgets =
    allHosts
    |> lib.attrValues
    |> lib.filter (host: host.config.custom.services.blocking-nameserver.enable)
    |> lib.map (host: {
      type = "dns-stats";
      title = host.config.networking.hostName;
      service = "adguard";
      url = "https://${host.config.custom.services.blocking-nameserver.gui.domain}/";
    });
in
{
  options.custom.web-services.homelab-dashboard = {
    enable = lib.mkEnableOption "";
    domain = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 63958;
    };
    searchEngine = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default =
        allHosts
        |> lib.attrValues
        |> lib.map (host: host.config.custom.web-services.searxng)
        |> lib.filter (searxng: searxng.enable)
        |> lib.map (searxng: searxng.domain)
        |> self.lib.exactlyOne "enabled SearXNG instance";
    };
  };

  config = lib.mkMerge [
    {
      custom.services.caddy.virtualHosts =
        dashboardAccessibleDomains
        |> lib.unique
        |> self.lib.genAttrs (_: {
          extraAllowedHosts =
            allHosts
            |> lib.attrValues
            |> lib.filter (host: host.config.custom.web-services.homelab-dashboard.enable)
            |> lib.map (host: host.config.networking.hostName);
        });
    }

    (lib.mkIf cfg.enable {
      services.glance = {
        enable = true;

        settings = {
          server.port = cfg.port;

          pages = lib.singleton {
            name = "Home";
            center-vertically = true;

            columns = [
              {
                size = "full";
                widgets =
                  lib.singleton {
                    type = "search";
                    search-engine = "https://${cfg.searchEngine}/search?q={QUERY}";
                    autofocus = true;
                  }
                  ++ applicationSitesWidgets
                  ++ lib.singleton perHostSitesWidget;
              }
              {
                size = "small";
                widgets = [
                  statusBadgeWidget
                  hostStatusWidget
                ]
                ++ dnsWidgets;
              }
            ];
          };
        };
      };

      custom = {
        services.caddy.virtualHosts.${cfg.domain} = {
          inherit (cfg) port;
          allowedGroups = [ "client" ];
        };

        meta.sites.${cfg.domain} = {
          title = "Homelab Dashboard";
          icon = "glance";
        };
      };
    })
  ];
}
