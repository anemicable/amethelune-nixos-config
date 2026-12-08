{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  herdr-core,
  fontconfig,
  freetype,
  libglvnd,
  libx11,
  libxcb,
  libxcursor,
  libxi,
  libxkbcommon,
  libxrandr,
  vulkan-loader,
  wayland,
}:

let
  runtimeLibs = [
    fontconfig
    freetype
    libglvnd
    libx11
    libxcb
    libxcursor
    libxi
    libxkbcommon
    libxrandr
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation rec {
  pname = "herdr-app";
  version = "0.1.20";

  src = fetchurl {
    url = "https://releases.herdr.dev/app/${version}/herdr-app-linux-x86_64.tar.gz";
    sha256 = "d52ba97b72b319e0457bccf97489cbea5b636fdbfbf8e50732fb7d17c2bcd2d4";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
    makeWrapper
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    libxcb
    libxkbcommon
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "herdr-app";
      desktopName = "Herdr";
      comment = "Terminals and coding agents that keep running";
      exec = "herdr-app";
      icon = "herdr-app";
      categories = [ "Development" ];
      startupWMClass = "herdr-app";
    })
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 herdr-app "$out/bin/herdr-app"
    install -Dm644 herdr-app.svg "$out/share/icons/hicolor/scalable/apps/herdr-app.svg"
    install -Dm644 LICENSE "$out/share/licenses/herdr-app/LICENSE"
    install -Dm644 THIRD-PARTY-NOTICES "$out/share/licenses/herdr-app/THIRD-PARTY-NOTICES"

    wrapProgram "$out/bin/herdr-app" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}:/run/opengl-driver/lib" \
      --prefix PATH : "${lib.makeBinPath [ herdr-core ]}"

    runHook postInstall
  '';

  meta = {
    description = "Native desktop client for Herdr — terminals and coding agents that keep running";
    homepage = "https://herdr.dev";
    mainProgram = "herdr-app";
    platforms = [ "x86_64-linux" ];
  };
}
