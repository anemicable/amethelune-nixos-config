{ lib }:
rec {
  # Derive effective GPU acceleration backend from host specs.
  resolveAcceleration =
    { specs, configured }:
    if configured != "auto" then
      configured
    else if specs.gpu == "amd" then
      "rocm"
    else if specs.gpu == "nvidia" then
      "cuda"
    else if specs.gpu == "intel" then
      "vulkan"
    else
      "cpu";

  # Effective GPU-addressable memory in GiB.
  # Unified-memory APUs (e.g. AMD Strix Halo) can address ~75% of system RAM via GTT
  # even when static BIOS UMA carveout (`vramGB`) is kept small (1-4 GiB).
  effectiveVramGB =
    specs:
    if specs.gpu == "none" then
      0
    else if specs.unifiedMemory then
      lib.max specs.vramGB ((specs.ramGB * 3) / 4)
    else
      specs.vramGB;

  # Derive a coarse hardware capability tier from host specs.
  # Used to resolve `"auto"` category modes and select appropriate model sizes.
  resolveHardwareTier =
    specs:
    let
      vram = effectiveVramGB specs;
      totalPool = specs.ramGB + specs.vramGB;
    in
    if vram >= 48 || (specs.unifiedMemory && totalPool >= 96) then
      "unified-max"
    else if vram >= 24 then
      "heavy"
    else if vram >= 12 then
      "standard"
    else if vram >= 4 then
      "compact"
    else
      "cpu-tiny";

  # Resolve `"auto"` modes per category using host specs.
  resolveModes =
    { cfg, specs }:
    let
      vram = effectiveVramGB specs;

      resolveAuto =
        {
          mode,
          lightMinVram,
          heavyMinVram,
          allowCpuLight ? false,
        }:
        if mode != "auto" then
          mode
        else if vram >= heavyMinVram then
          "heavy"
        else if vram >= lightMinVram || allowCpuLight then
          "light"
        else
          "off";
    in
    {
      text = resolveAuto {
        mode = cfg.text.mode;
        lightMinVram = 4;
        heavyMinVram = 24;
        allowCpuLight = specs.ramGB >= 16;
      };
      chat = cfg.chat.mode;
      roleplay = cfg.roleplay.mode;
      voice = resolveAuto {
        mode = cfg.voice.mode;
        lightMinVram = 4;
        heavyMinVram = 12;
        allowCpuLight = true;
      };
      image = resolveAuto {
        mode = cfg.image.mode;
        lightMinVram = 8;
        heavyMinVram = 24;
      };
      video = resolveAuto {
        mode = cfg.video.mode;
        lightMinVram = 24;
        heavyMinVram = 48;
      };
    };

  # Spec-driven default Ollama model catalog, keyed by modelSet and hardwareTier.
  modelsForSet =
    { tier, set }:
    let
      catalog = {
        embeddings = {
          cpu-tiny = [ "nomic-embed-text" ];
          compact = [ "nomic-embed-text" ];
          standard = [ "nomic-embed-text" ];
          heavy = [ "nomic-embed-text" ];
          unified-max = [ "nomic-embed-text" ];
        };
        general = {
          cpu-tiny = [ "qwen3:1.7b" ];
          compact = [ "qwen3:4b" ];
          standard = [ "qwen3:14b" ];
          heavy = [ "qwen3:32b" ];
          unified-max = [
            "qwen4:35b-a3b"
            "qwen3:30b-a3b"
            "qwen3:32b"
          ];
        };
        coding = {
          cpu-tiny = [ "qwen2.5-coder:1.5b" ];
          compact = [ "qwen2.5-coder:7b" ];
          standard = [ "qwen2.5-coder:14b" ];
          heavy = [ "qwen2.5-coder:32b" ];
          unified-max = [
            "qwen2.5-coder:7b"
            "qwen2.5-coder:32b"
          ];
        };
        roleplay = {
          cpu-tiny = [ "gemma3:4b" ];
          compact = [ "gemma3:4b" ];
          standard = [ "gemma3:12b" ];
          heavy = [ "gemma3:27b" ];
          unified-max = [
            "gemma3:27b"
          ];
        };
      };
    in
    catalog.${set}.${tier} or [ ];

  resolveOllamaModels =
    {
      cfg,
      tier,
    }:
    lib.unique (
      lib.concatMap (set: modelsForSet { inherit tier set; }) cfg.text.modelSets ++ cfg.text.extraModels
    );
}
