{ pkgs, ... }:
{
  fonts = {
    enableDefaultPackages = true;

    packages = with pkgs; [
      # Material Design & popular modern UI fonts
      inter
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

      # Code & Nerd Fonts
      googlesans-code
      nerd-fonts.googlesanscode
      hack-font
      nerd-fonts.hack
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
      nerd-fonts.symbols-only

      # Material & UI icon fonts
      material-symbols
      material-design-icons
      material-icons
      font-awesome

      # Broad Unicode, CJK & emoji coverage
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      noto-fonts-color-emoji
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
