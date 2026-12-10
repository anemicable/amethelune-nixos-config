{
  config,
  lib,
  ...
}:
let
  aiLib = import ./lib.nix { inherit lib; };
  cfg = config.amethelune.features.ai;
  specs = config.amethelune.host.specs;
  host = config.amethelune.host.name;
  containersBackend = config.amethelune.features.containers.backend;

  effectiveAccel = aiLib.resolveAcceleration {
    inherit specs;
    configured = cfg.acceleration;
  };
  resolved = aiLib.resolveModes { inherit cfg specs; };
  effectiveVram = aiLib.effectiveVramGB specs;

  enabled = resolved.image != "off" || resolved.video != "off";
  isHeavy = resolved.image == "heavy" || resolved.video != "off";
  useRocm = effectiveAccel == "rocm";
  useCuda = effectiveAccel == "cuda";
  bindHost = if (cfg.tailscale.expose && !cfg.tailscale.https) then "0.0.0.0" else "127.0.0.1";

  defaultImage =
    if useRocm then
      "yanwk/comfyui-boot:rocm"
    else if useCuda then
      "yanwk/comfyui-boot:cu126-slim"
    else
      "yanwk/comfyui-boot:cpu";

  imageTag = if cfg.image.containerImage != null then cfg.image.containerImage else defaultImage;

  dataDir = "${cfg.storageDir}/comfyui";
  cliArgs = lib.concatStringsSep " " (
    [
      "--listen"
      bindHost
      "--port"
      (toString cfg.image.port)
    ]
    ++ lib.optionals (isHeavy && effectiveVram >= 24) [ "--highvram" ]
  );
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = containersBackend != "off";
        message = "amethelune.features.ai.image/video requires amethelune.features.containers.backend (docker or podman) on '${host}'.";
      }
    ];

    virtualisation.oci-containers = {
      backend = lib.mkDefault containersBackend;

      containers.comfyui = {
        image = imageTag;
        autoStart = cfg.image.autoStart || cfg.video.autoStart;

        extraOptions = [
          "--network=host"
          "--ipc=host"
        ]
        ++ lib.optionals useRocm [
          "--device=/dev/kfd"
          "--device=/dev/dri"
          # Pass numeric host GIDs so Docker doesn't fail looking up `render` in the container's /etc/group
          "--group-add=${toString config.ids.gids.video}"
          "--group-add=${toString config.ids.gids.render}"
          "--security-opt=seccomp=unconfined"
        ]
        ++ lib.optionals useCuda [
          "--gpus=all"
        ];

        volumes = [
          "${dataDir}/storage:/root"
          "${dataDir}/models:/root/ComfyUI/models"
          "${dataDir}/custom_nodes:/root/ComfyUI/custom_nodes"
          "${dataDir}/input:/root/ComfyUI/input"
          "${dataDir}/output:/root/ComfyUI/output"
          "${dataDir}/user:/root/ComfyUI/user"
        ];

        environment = {
          CLI_ARGS = cliArgs;
        }
        // lib.optionalAttrs useRocm {
          TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL = "1";
        }
        // lib.optionalAttrs (useRocm && cfg.rocmOverrideGfx != null) {
          HSA_OVERRIDE_GFX_VERSION = cfg.rocmOverrideGfx;
        };
      };
    };

    # Exclude massive re-downloadable checkpoints and container runtime cache from Borg,
    # while keeping `${dataDir}/user` (saved workflows) and `${dataDir}/output` backed up.
    amethelune.features.backups.borg.extraExcludes = [
      "/persist${dataDir}/models"
      "/persist${dataDir}/storage"
    ];

    systemd.tmpfiles.rules = [
      "d ${cfg.storageDir} 0755 root root -"
      "d ${dataDir} 0755 root root -"
      "d ${dataDir}/storage 0755 root root -"
      "d ${dataDir}/models 0755 root root -"
      "d ${dataDir}/custom_nodes 0755 root root -"
      "d ${dataDir}/input 0755 root root -"
      "d ${dataDir}/output 0755 root root -"
      "d ${dataDir}/user 0755 root root -"
    ];
  };
}
