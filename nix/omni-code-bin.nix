{ lib, stdenv, fetchurl, autoPatchelfHook, makeWrapper, alsa-lib, gtk3, webkitgtk_4_1, glib, gst_all_1
, libpulseaudio, lz4, libGL, libx11, libxcb, wayland, libgbm, libdrm, xz, zlib
, freetype, harfbuzz, fontconfig, fribidi, libepoxy, pulseaudio, ffmpeg-headless }:

stdenv.mkDerivation rec {
  pname = "omni-code";
  version = "0.8.0-beta.3";

  src = fetchurl {
    url = "https://github.com/omni-stream-ai/omni-code/releases/download/v${version}/omni-code-linux-x86_64.tar.gz";
    hash = "sha256-3OlBEnbNxKUS2CVUQZlEj7D25O+rzhfVKH1KBLeGgG8=";
  };

  nativeBuildInputs = [ autoPatchelfHook makeWrapper ];
  buildInputs = [
    alsa-lib gtk3 webkitgtk_4_1 glib gst_all_1.gstreamer gst_all_1.gst-plugins-base
    libpulseaudio lz4 libGL libx11 libxcb wayland libgbm libdrm xz zlib
    freetype harfbuzz fontconfig fribidi libepoxy
  ];
  autoPatchelfIgnoreMissingDeps = [ "libjvm.so" ];

  unpackPhase = ''
    tar -xzf $src
    cd omni-code-linux-x86_64
  '';

  installPhase = ''
    mkdir -p $out/opt/omni-code $out/bin $out/share/applications $out/share/metainfo $out/share/licenses/omni-code
    cp -r . $out/opt/omni-code/
    launcher="$out/opt/omni-code/omni_code"
    if [ -x "$out/opt/omni-code/AppRun" ]; then
      launcher="$out/opt/omni-code/AppRun"
    fi
    makeWrapper "$launcher" $out/bin/omni-code \
      --prefix PATH : ${lib.makeBinPath [ pulseaudio ffmpeg-headless ]} \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : ${lib.makeSearchPath "lib/gstreamer-1.0" [ gst_all_1.gst-plugins-base ]}
    install -Dm644 ${./omni-code.desktop} $out/share/applications/omni-code.desktop
    install -Dm644 ${./omni-code.metainfo.xml} $out/share/metainfo/com.omnistreamai.code.metainfo.xml
    install -Dm644 ${../assets/app-icon.svg} $out/share/icons/hicolor/scalable/apps/com.omnistreamai.code.svg
    install -Dm644 ${../web/icons/Icon-512.png} $out/share/icons/hicolor/512x512/apps/com.omnistreamai.code.png
    install -Dm644 ${../LICENSE} $out/share/licenses/omni-code/LICENSE
  '';

  meta = {
    description = "Flutter desktop client for managing coding agent sessions";
    homepage = "https://github.com/omni-stream-ai/omni-code";
    changelog = "https://github.com/omni-stream-ai/omni-code/releases/tag/v${version}";
    downloadPage = "https://github.com/omni-stream-ai/omni-code/releases";
    license = lib.licenses.mit;
    mainProgram = "omni-code";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
