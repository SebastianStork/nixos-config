{
  config,
  pkgs,
  pkgs-unstable,
  lib,
  ...
}:
{
  options.custom.services.syncthing = {
    tray.enable = lib.mkEnableOption "";
    folders = lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [ ];
    };
  };

  config = lib.mkIf config.custom.services.syncthing.tray.enable {
    services.syncthing.tray = {
      enable = true;
      package =
        let
          stableHasFix =
            pkgs.kdePackages.qtutilities.patches or [ ]
            |> lib.all (
              patch: (patch.outputHash or null) != "sha256-w4fD73eiDZMy2iZtDykAAdI0GT4/9PptCxbiQPX5ZP4="
            );
        in
        if stableHasFix then
          lib.warn ''
            syncthing: stable `qtutilities` now includes the patch hash fix; remove the unstable Syncthing Tray fallback
          '' pkgs.syncthingtray-minimal
        else
          pkgs-unstable.syncthingtray-minimal;
    };
  };
}
