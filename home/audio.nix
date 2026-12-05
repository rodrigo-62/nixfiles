{ pkgs, ... }:

# Music production
let
  # autotune / pitch shifter (free edition, not in nixpkgs)
  graillon = pkgs.stdenv.mkDerivation rec {
    pname = "graillon-free";
    version = "3.2";
    src = pkgs.fetchzip {
      url = "https://www.auburnsounds.com/downloads/Graillon-FREE-${version}.zip";
      hash = "sha256-dtbVv3FubdgkcojUnuhbhqfb86hKwtfsV6yEM1lvtcg=";
      stripRoot = false;
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.libx11 pkgs.stdenv.cc.cc.lib ];
    installPhase = ''
      mkdir -p $out/lib/vst3
      cp -r Graillon-FREE-${version}/Linux/Linux-64b-VST3-FREE/*.vst3 $out/lib/vst3/
    '';
  };

  # stem splitter, on the CPU (nixpkgs' demucs-rs outputs only NaNs on this GPU)
  # first run downloads ~1 GB into ~/.cache
  demucs = pkgs.writeShellScriptBin "demucs" ''
    export SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt
    exec ${pkgs.uv}/bin/uv tool run --python 3.12 --torch-backend cpu \
      --from 'demucs==4.0.1' --with 'torch<2.9' --with 'torchaudio<2.9' \
      --with soundfile --with 'numpy<2.3' demucs "$@"
  '';
in
{
  home.packages = with pkgs; [
    (reaper.override { jackLibrary = pipewire.jack; }) # JACK through PipeWire
    pipewire.jack # pw-jack, to run other JACK apps
    qpwgraph
    vital            # synth
    surge-xt         # synth
    decent-sampler   # pianos and other sampled instruments
    x42-avldrums     # acoustic drums
    dragonfly-reverb
    chow-tape-model  # tape warmth
    graillon         # autotune
    openutau         # vocaloid-style singing
    demucs           # split songs into stems
    cardinal # modular synth
    # ratatouille-lv2 # guitar amp simulator
    # sfizz
    # hydrogen
    # lsp-plugins
  ];

  # REAPER extensions
  xdg.configFile."REAPER/UserPlugins/reaper_sws-x86_64.so".source =
    "${pkgs.reaper-sws-extension}/UserPlugins/reaper_sws-x86_64.so";
  xdg.configFile."REAPER/UserPlugins/reaper_reapack-x86_64.so".source =
    "${pkgs.reaper-reapack-extension}/UserPlugins/reaper_reapack-x86_64.so";

  xdg.desktopEntries.cardinal = {
    name = "Cardinal";
    exec = "pw-jack Cardinal";
    categories = [ "AudioVideo" "Audio" ];
  };
}
