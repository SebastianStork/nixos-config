{
  config,
  inputs,
  pkgs,
  pkgs-unstable,
  lib,
  ...
}:
{
  imports = [
    "${inputs.home-manager-unstable}/modules/programs/herdr-core.nix"
    "${inputs.home-manager-unstable}/modules/programs/herdr-desktop.nix"
  ];

  options.custom.programs.herdr.enable = lib.mkEnableOption "";

  config = lib.mkIf config.custom.programs.herdr.enable {
    programs.herdr = {
      core.enable = false;
      desktop = {
        enable = true;
        package = pkgs-unstable.herdr-desktop.overrideAttrs (old: {
          postPatch = old.postPatch + ''
            # Set the default shape without overriding cursor requests from programs.
            substituteInPlace src/vt.rs \
              --replace-fail 'let cluster = GhosttyTerminalModeConfig' \
                'let cursor_style = GHOSTTY_TERMINAL_CURSOR_STYLE_BAR;
                        ok(ghostty_terminal_set(term, GHOSTTY_TERMINAL_OPT_DEFAULT_CURSOR_STYLE,
                            &cursor_style as *const _ as *const c_void), "default_cursor_style");
                        let cluster = GhosttyTerminalModeConfig'
          '';
        });
        mutableSettings = true;
        settings = {
          ui_font = lib.head config.fonts.fontconfig.defaultFonts.sansSerif;
          sounds.enabled = false;
          telemetry = false;
        };
      };
    };

    xdg.configFile = {
      "herdr-app/layouts/minimal.json".source =
        pkgs-unstable.runCommand "herdr-minimal.json" { nativeBuildInputs = [ pkgs-unstable.jq ]; }
          ''
            jq '
              walk(if type == "object" then del(.pane.header) else . end)
              | .title = "Herdr Minimal"
              | .options.pane_gaps.default = "4"
              | .terminal_padding[1] = .terminal_padding[0]
              | .toast = "desktop-toast"
            ' ${pkgs-unstable.herdr-desktop.src}/defaults/layouts/main.json > "$out"
          '';

      "herdr-app/mods/desktop-toast".source =
        pkgs.runCommand "herdr-desktop-toast"
          { toast = "${pkgs-unstable.herdr-desktop.src}/defaults/mods/toast"; }
          ''
            mkdir -p "$out"
            cp "$toast/mod.json" "$out/mod.json"
            cp "$toast/main.js" "$out/toast.js"
            cat > "$out/main.js" <<'EOF'
            import { checking, exec, props } from "herdr";
            import Toast from "./toast.js";

            export default class DesktopToast extends Toast {
              init(p, cx) {
                super.init?.(p, cx);
                const note = props() ?? p;
                if (checking() || note?.action?.name !== "agent.focus" || note.level !== "info" ||
                    typeof note.title !== "string" || !note.title.endsWith(" finished")) return;

                cx.spawn(async () => {
                  try {
                    const result = await exec("${lib.getExe' pkgs.libnotify "notify-send"}",
                      ["--app-name=Herdr", "--", note.title, note.body ?? ""], { timeout: 5000 });
                    if (result.code !== 0) console.warn("Herdr desktop notification failed:", result.stderr);
                  } catch (error) {
                    console.warn("Herdr desktop notification failed:", String(error));
                  }
                });
              }
            }
            EOF
          '';
    };
  };
}
