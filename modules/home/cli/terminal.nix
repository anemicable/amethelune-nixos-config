{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    plugins = [
      {
        name = "powerlevel10k";
        src = pkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
    ];

    initContent = lib.mkAfter ''
      source ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh

      # Source p10k config (generate once with `p10k configure`)
      [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

      typeset -g POWERLEVEL9K_PROMPT_ADD_NEWLINE=true
    '';
  };

  home.sessionPath = [
    "${config.home.homeDirectory}/.local/bin"
  ];

  programs.ghostty = {
    enable = true;
    settings = {
      background = "#101010";
      font-family = "Hack Nerd Font";
      font-size = 9;
      adjust-cell-height = 1;

      window-padding-x = 15;
      window-padding-y = 15;
      window-padding-balance = true;

      background-opacity = 0.95;
      background-blur-radius = 20;

      window-save-state = "always";
      cursor-style = "block";
      shell-integration = "zsh";
    };
  };

  programs.tmux = {
    enable = true;
    plugins = with pkgs.tmuxPlugins; [
      sensible
      resurrect
      continuum
    ];
    extraConfig = ''
      set -g mouse on
      set -g default-terminal "tmux-256color"
    '';
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    # Let Atuin own Ctrl-R history search while keeping fzf for Ctrl-T / Alt-C
    historyWidget.zsh.command = "";
  };

  programs.atuin = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
