{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  buildInputs = with pkgs; [
    cmake
    git
  ];

  shellHook = ''
    echo "VoiceInk build environment"
    echo "cmake version: $(cmake --version | head -1)"
  '';
}
