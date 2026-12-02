{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  multiverse = inputs.multiverse.lib.mkMultiverse { inherit (pkgs.stdenv.hostPlatform) system; };
  hyprlandPkgs = multiverse.revOf "hyprland" "0.56.2" |> multiverse.at;
in
{
  options.custom.desktop.hyprland.enable = lib.mkEnableOption "";

  config = lib.mkIf config.custom.desktop.hyprland.enable {
    programs.hyprland = {
      enable = true;
      package = hyprlandPkgs.hyprland;
      portalPackage = hyprlandPkgs.xdg-desktop-portal-hyprland;
    };

    environment.sessionVariables.NIXOS_OZONE_WL = "1";

    services.gvfs.enable = true;
  };
}
