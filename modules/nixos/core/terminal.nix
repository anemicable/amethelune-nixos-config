{ ... }:
{
  programs.zsh.enable = true;

  environment.shellAliases = {
    rebuild = "nh os switch";
  };
}
