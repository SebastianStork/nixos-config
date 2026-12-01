{
  config,
  inputs,
  pkgs,
  pkgs-unstable,
  lib,
  ...
}:
{
  options.custom.programs.vscode.enable = lib.mkEnableOption "";

  config = lib.mkIf config.custom.programs.vscode.enable {
    programs.vscode = {
      enable = true;
      package = pkgs-unstable.vscode;
      profiles.default = {
        extensions =
          let
            vscode-extensions =
              inputs.vscode-extensions.extensions.${pkgs.stdenv.hostPlatform.system}.forVSCodeVersion
                config.programs.vscode.package.version;
            inherit (vscode-extensions) open-vsx vscode-marketplace;

          in
          [
            # Theming
            open-vsx.github.github-vscode-theme
            open-vsx.pkief.material-icon-theme

            # Language Servers
            open-vsx.jnoortheen.nix-ide
            open-vsx.golang.go
            open-vsx.ms-python.python
            open-vsx.llvm-vs-code-extensions.vscode-clangd
            vscode-marketplace.roclang.roc
            #open-vsx.rust-lang.rust-analyzer
            #open-vsx.dart-code.flutter
          ];
      };
    };

    systemd.user.tmpfiles.rules =
      let
        settings = lib.replaceStrings [ "," ] [ ",\\n" ] (
          lib.toJSON {
            "extensions.autoCheckUpdates" = false;
            "editor.fontFamily" = "monospace";
            "editor.fontSize" = 13;
            "window.zoomLevel" = 0.5;
            "workbench.iconTheme" = "material-icon-theme";
            "workbench.sideBar.location" = "right";
            "workbench.editor.decorations.colors" = false;
            "editor.renderWhitespace" = "none";
            "editor.minimap.enabled" = false;
            "editor.formatOnSave" = true;
            "explorer.confirmDelete" = false;
            "explorer.confirmDragAndDrop" = false;
            "files.autoSave" = "afterDelay";
            "update.mode" = "none";
            "window.titleBarStyle" = "custom";
            "git.autofetch" = true;
            "git.confirmSync" = false;
            "git.suggestSmartCommit" = false;
            "nix.enableLanguageServer" = true;
            "nix.serverPath" = lib.getExe pkgs.nixd;
            "nix.formatterPath" = lib.getExe pkgs.nixfmt;
            "nix.serverSettings.nixd.formatting.command" = [ (lib.getExe pkgs.nixfmt) ];
            "github.copilot.enable"."*" = false;
            "chat.fontSize" = 15;
            "chat.editor.fontSize" = 15;
            "workbench.colorTheme" =
              {
                dark = "GitHub Dark";
                light = "GitHub Light";
              }
              .${config.custom.theme};
          }
        );
      in
      [
        "f+! %h/.config/Code/User/settings.json - - - - ${settings}"
        "f+ %h/.config/Code/User/settings-default.json - - - - ${settings}"
      ];
  };
}
