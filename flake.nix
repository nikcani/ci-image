{
  description = "Container image for Forgejo Actions runner pods: the runner and a fixed set of tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Jobs run in host mode, straight in this image, so everything a job may call is here.
      tools = with pkgs; [
        forgejo-runner
        # What a workflow step and `actions/checkout` expect of a host.
        bashInteractive
        coreutils
        findutils
        diffutils
        gnugrep
        gnused
        gawk
        gnutar
        gzip
        zstd
        which
        git
        curl
        jq
        cacert
        # JavaScript: the runner starts JavaScript actions with `node`.
        nodejs_26
        bun
        # Rust and what a Tauri 2 build links against (see buildEnv below).
        cargo
        rustc
        clippy
        rustfmt
        stdenv.cc
        pkg-config
        # A screen for checks that drive the built program.
        xvfb
        xdotool
        imagemagick
        procps
        fontconfig
      ];

      # Libraries a Tauri 2 program on Linux builds against.
      libraries = with pkgs; [
        webkitgtk_4_1
        gtk3
        libsoup_3
        glib
        glib-networking
        openssl
        cairo
        pango
        gdk-pixbuf
        atk
        librsvg
      ];

      # Nix has no global library path: compiler and pkg-config find libraries through
      # environment variables that a dev shell would set. This writes those variables into
      # a file that every bash in the image sources (BASH_ENV), interactive or not.
      buildEnv =
        pkgs.runCommand "build-env"
          {
            nativeBuildInputs = [
              pkgs.pkg-config
              pkgs.stdenv.cc
            ];
            buildInputs = libraries;
          }
          ''
            mkdir -p $out/etc
            {
              export -p | grep -E '^declare -x (PKG_CONFIG_PATH|NIX_CFLAGS_COMPILE|NIX_LDFLAGS|NIX_CC_WRAPPER_TARGET|NIX_BINTOOLS_WRAPPER_TARGET|NIX_PKG_CONFIG_WRAPPER_TARGET|NIX_HARDENING_ENABLE)'
              # GTK file dialogs need the GSettings schemas, WebKitGTK's spell checker looks
              # for hunspell dictionaries in <XDG_DATA_DIRS>/hunspell.
              echo 'export XDG_DATA_DIRS=${pkgs.hunspellDicts.de_DE}/share:${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}:${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}'
              echo 'export GIO_MODULE_DIR=${pkgs.glib-networking}/lib/gio/modules'
              # Prebuilt binaries from npm link against liblzma (the Tauri CLI) and libstdc++.
              echo 'export LD_LIBRARY_PATH=${
                pkgs.lib.makeLibraryPath [
                  pkgs.xz
                  pkgs.stdenv.cc.cc.lib
                ]
              }'
              # Blank windows without a GPU otherwise.
              echo 'export WEBKIT_DISABLE_DMABUF_RENDERER=1'
            } > $out/etc/build-env.sh
          '';

      # uid 1000 with a writable home on /data, like the upstream runner image.
      user = pkgs.runCommand "runner-user" { } ''
        mkdir -p $out/etc
        echo 'root:x:0:0:root:/root:/bin/sh' > $out/etc/passwd
        echo 'runner:x:1000:1000:runner:/data:/bin/bash' >> $out/etc/passwd
        echo 'root:x:0:' > $out/etc/group
        echo 'runner:x:1000:' >> $out/etc/group
        echo 'hosts: files dns' > $out/etc/nsswitch.conf
      '';

      image = pkgs.dockerTools.buildLayeredImage {
        name = "ghcr.io/nikcani/ci-image";
        tag = "latest";
        contents = tools ++ [
          user
          buildEnv
          pkgs.dockerTools.usrBinEnv
          pkgs.dockerTools.binSh
        ];
        # /data and /tmp are mounted by the pod; these exist so the image also runs alone.
        extraCommands = ''
          mkdir -p data tmp
          chmod 1777 data tmp
          # Prebuilt programs (Claude Code, the Tauri CLI from npm) ask for the loader at
          # its usual path, which a Nix image does not have by itself.
          mkdir -p lib64
          ln -s ${pkgs.glibc}/lib/ld-linux-x86-64.so.2 lib64/ld-linux-x86-64.so.2
        '';
        config = {
          User = "1000:1000";
          WorkingDir = "/data";
          Env = [
            "HOME=/data"
            "PATH=/bin:/usr/bin"
            "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
            "GIT_SSL_CAINFO=/etc/ssl/certs/ca-bundle.crt"
            "NIX_SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
            "LANG=C.UTF-8"
            "BASH_ENV=/etc/build-env.sh"
            # One font, so a program on the virtual screen can draw text at all.
            "FONTCONFIG_FILE=${pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; }}"
          ];
          Cmd = [ "/bin/bash" ];
          Labels = {
            "org.opencontainers.image.source" = "https://github.com/nikcani/ci-image";
            "org.opencontainers.image.description" =
              "Forgejo Actions runner with a fixed set of tools, for jobs in host mode and for agent pods";
          };
        };
      };
    in
    {
      packages.${system} = {
        inherit image;
        default = image;
      };
      formatter.${system} = pkgs.nixfmt-tree;
    };
}
