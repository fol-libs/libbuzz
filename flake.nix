{
  description = "libbuzz FOL development shell";

  nixConfig = {
    extra-substituters = [ "https://cache.bresilla.com/bresilla" ];
    extra-trusted-public-keys = [
      "bresilla:zsecaZYIrjCJQS4AuGPmEVU5PRkiMmB/Mds3KaCzTvE="
    ];
  };

  inputs = {
    fol.url = "github:fol-lang/fol";
    nixpkgs.follows = "fol/nixpkgs";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    { nixpkgs, flake-utils, fol, ... }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
        };

        ps = pkgs.pkgsStatic;

        staticLibDeps = [
          ps.freetype
          ps.harfbuzz
          ps.fontconfig.lib
          ps.zlib
          ps.bzip2
          ps.libpng
          ps.brotli.lib
          ps.expat
          ps.glib
          ps.pcre2
          ps.graphite2
        ];

        staticPkgConfigs = [
          ps.freetype.dev
          ps.harfbuzz.dev
          ps.fontconfig.dev
          ps.zlib.dev
          ps.bzip2.dev
          ps.libpng.dev
          ps.brotli.dev
          ps.expat.dev
          ps.glib.dev
          ps.pcre2.dev
        ];
      in
      {
        devShells.default = pkgs.mkShell {
          hardeningDisable = [ "fortify" "fortify3" ];
          packages = [
            fol.packages.${system}.default
            pkgs.git-cliff
            pkgs.clang
            pkgs.mold
            pkgs.pkg-config
            pkgs.fontconfig.bin
            ps.stdenv.cc
          ] ++ staticLibDeps ++ staticPkgConfigs;

          CC_x86_64_unknown_linux_musl = "${ps.stdenv.cc}/bin/x86_64-unknown-linux-musl-gcc -static";
          CC_x86_64_unknown_linux_gnu = "${ps.stdenv.cc}/bin/x86_64-unknown-linux-musl-gcc -static";

          PKG_CONFIG_PATH = pkgs.lib.makeSearchPath "lib/pkgconfig" staticPkgConfigs;
          LIBRARY_PATH = pkgs.lib.makeLibraryPath staticLibDeps;
        };
      }
    );
}
