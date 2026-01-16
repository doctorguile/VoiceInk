{
  description = "VoiceInk build environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "aarch64-darwin";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = with pkgs; [
          cmake
          git
        ];

        # Don't use nix's SDK - use system Xcode
        shellHook = ''
          echo "VoiceInk build environment (nixpkgs 25.11)"
          echo "cmake version: $(cmake --version | head -1)"

          # Add system paths for Xcode tools
          export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

          # Clear nix's C/CXX compiler overrides to use Xcode's
          unset CC CXX NIX_CFLAGS_COMPILE NIX_LDFLAGS
        '';
      };
    };
}
