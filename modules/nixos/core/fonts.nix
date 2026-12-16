{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.amethelune.fonts) extended;
in
{
  fonts = {
    enableDefaultPackages = true;

    packages =
      with pkgs;
      [
        # Core UI, Ghostty terminal, icon & Unicode/emoji fonts (always present)
        inter
        nerd-fonts.hack
        nerd-fonts.symbols-only
        material-symbols
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
      ]
      ++ lib.optionals extended [
        # Extended Material Design & popular modern UI fonts
        roboto
        roboto-flex
        roboto-serif
        roboto-mono
        plus-jakarta-sans
        rubik
        lexend
        poppins
        dm-sans
        figtree
        montserrat
        open-sans
        ibm-plex
        geist-font
        ubuntu-sans
        ubuntu-sans-mono

        # Everyday reading, modern UI & Microsoft/Office compatibility fonts
        atkinson-hyperlegible-next
        adwaita-fonts
        work-sans
        lato
        nunito
        source-sans
        source-serif
        corefonts
        vista-fonts
        liberation_ttf

        # Extended code & Nerd Fonts
        googlesans-code
        nerd-fonts.googlesanscode
        hack-font
        jetbrains-mono
        nerd-fonts.jetbrains-mono
        fira-code
        nerd-fonts.fira-code
        cascadia-code
        nerd-fonts.caskaydia-cove
        monaspace
        nerd-fonts.monaspace
        nerd-fonts.geist-mono
        nerd-fonts.roboto-mono
        nerd-fonts.iosevka

        # Extended Material & UI icon fonts
        material-design-icons
        material-icons
        font-awesome

        # Extended CJK serif coverage
        noto-fonts-cjk-serif
      ];

    fontconfig.defaultFonts = {
      sansSerif = [
        "DejaVu Sans"
        "Noto Sans CJK SC"
      ];
      serif = [
        "DejaVu Serif"
        "Noto Serif CJK SC"
      ];
      monospace = [
        "DejaVu Sans Mono"
        "Noto Sans Mono CJK SC"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };
}
