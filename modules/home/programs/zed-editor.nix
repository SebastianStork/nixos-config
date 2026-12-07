{
  config,
  lib,
  pkgs-unstable,
  ...
}:
{
  options.custom.programs.zed-editor.enable = lib.mkEnableOption "";

  config = lib.mkIf config.custom.programs.zed-editor.enable {
    home.packages = [ pkgs-unstable.zed-editor ];

    custom.services.syncthing.folders = [ ".config/zed" ];
  };
}
