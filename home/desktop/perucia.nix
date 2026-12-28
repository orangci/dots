{
  config,
  lib,
  inputs,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf singleton;
  cfg = config.hmModules.desktop.perucia;
  hypr = lib.my.hyprlandLua;
in
{
  imports = singleton inputs.perucia.homeModules.default;
  options.hmModules.desktop.perucia.enable = mkEnableOption "perucia, the desktop shell";

  config = mkIf cfg.enable {
    # temporary-bypass: pywalfox-native's pname isn't its project's name, which nixpkgs' new
    # metadata check refuses; drop once nixpkgs' pywalfox-native builds
    nixpkgs.overlays = singleton (
      _: prev: {
        pywalfox-native = prev.pywalfox-native.overridePythonAttrs { dontCheckPythonMetadata = true; };
      }
    );
    programs.perucia = {
      enable = true;
      apps = {
        kitty.enable = true;
        gtk.enable = true;
        firefox.enable = true;
        vscodium.enable = true;
        obsidian.enable = true;
      };
      settings = {
        wallpaper = {
          directory = "${config.xdg.userDirs.pictures}/walls";
          rotation = "random";
          interval = 20;
        };
        # pyminaret already announces each prayer; perucia's reminders before it stay
        prayer.notify = false;
        # firefox's clutter, which perucia's userChrome hides
        apps.firefoxHide = [
          "#firefox-view-button"
          "#alltabs-button"
          ".titlebar-spacer"
          ".titlebar-close"
          "#reader-mode-button"
          ".tab-close-button"
          "#tracking-protection-icon-container"
          "#tabs-newtab-button"
          ".bookmark-item .toolbarbutton-icon"
          "#context-navigation"
          "#context-sep-navigation"
          "#context-savepage"
          "#context-bookmarklink"
          "#context-savelink"
          "#context-inspect-a11y"
          "#context-undo"
          "#context-redo"
          "#context-sep-redo"
          "#context-cut"
          "#context-copy"
          "#context-paste"
          "#context-delete"
          "#context-selectall"
          "#context-sep-selectall"
          "#spell-check-enabled"
          "#context-sep-bidi"
        ];
        # what the old cheatsheet left off
        cheatsheet.hide = [
          "Move Focus"
          "Move Window"
          "XF86"
          "mouse"
        ];
      };
    };

    # perucia recolours these at runtime; stylix keeps their fonts. fish's colours are a
    # script that would paint the terminal back over perucia's
    stylix.targets = {
      kitty.colors.enable = false;
      gtk.colors.enable = false;
      vscode.colors.enable = false;
      fish.colors.enable = false;
      firefox = {
        colors.enable = false;
        colorTheme.enable = lib.mkForce false;
      };
    };

    # globals reach the shell without spawning anything; the cli is for flags
    wayland.windowManager.hyprland.settings.bind =
      hypr.bindd [
        "SUPER, R, Open Launcher, global, perucia:launcher"
        "SUPER, K, Open Launcher, global, perucia:launcher"
        "SUPER, PERIOD, Emoji Picker, global, perucia:launcherEmoji"
        "SUPER, V, Open Clipboard, global, perucia:launcherClipboard"
        "SUPERSHIFT, V, Clear Clipboard, exec, perucia clipboard clear"
        "SUPER, A, Open Notifications, global, perucia:notifications"
        "SUPERSHIFT, A, Clear Notifications, exec, perucia notifications clear"
        "SUPER, I, Open Control Centre, global, perucia:controlCentre"
        "SUPER, BACKSLASH, Open Session Menu, global, perucia:session"
        "SUPERSHIFT, SLASH, Open Cheatsheet, global, perucia:cheatsheet"
        "ALT, Tab, Switch Window, global, perucia:altTab"
        "ALTSHIFT, Tab, Switch Window Back, global, perucia:altTabBack"
        "SUPER, S, Area Screenshot, global, perucia:screenshotArea"
        "SUPERSHIFT, S, Area Screenshot (With Editor), exec, perucia screenshot area --edit"
        "SUPERSHIFT, T, Copy Text From Screenshot, global, perucia:screenshotText"
        "SUPERALT, C, Colour Picker, global, perucia:pickColour"
        "SUPER, O, Start/Stop Screen Recording, global, perucia:recordScreen"
        "SUPERCONTROL, O, Record Area, global, perucia:recordArea"
        "SUPERSHIFT, O, Stop Screen Recording, global, perucia:recordStop"
        "SUPER, L, Lock Screen, global, perucia:lock"
        ",XF86HomePage, Lock Screen, global, perucia:lock"
        "SUPER, APOSTROPHE, Randomise Wallpaper, global, perucia:wallpaperRandom"
        "SUPERSHIFT, APOSTROPHE, Pick Wallpaper, global, perucia:launcherWallpapers"
        "SUPERSHIFT, M, Mute Microphone, global, perucia:micMute"
        "SUPER, P, Pause Media, global, perucia:playPause"
        "SUPERSHIFT, P, Next Media, global, perucia:next"
        "SUPERALT, P, Previous Media, global, perucia:previous"
        ",XF86AudioMute, Mute Audio, global, perucia:mute"
        ",XF86AudioPlay, Play Media, global, perucia:playPause"
        ",XF86AudioPause, Pause Media, global, perucia:playPause"
        ",XF86AudioNext, Next Media, global, perucia:next"
        ",XF86AudioPrev, Previous Media, global, perucia:previous"
      ]
      ++ hypr.bindld [ ",Print, Fullscreen Screenshot, exec, perucia screenshot screen --edit" ]
      # brightness goes through perucia too, or the osd never hears of it
      ++ hypr.bindde [
        ",XF86AudioRaiseVolume, Raise Volume, global, perucia:volumeUp"
        ",XF86AudioLowerVolume, Lower Volume, global, perucia:volumeDown"
        ",XF86MonBrightnessUp, Raise Brightness, global, perucia:brightnessUp"
        ",XF86MonBrightnessDown, Lower Brightness, global, perucia:brightnessDown"
      ];
  };
}
