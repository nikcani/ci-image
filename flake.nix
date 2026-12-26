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
      ];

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
          pkgs.dockerTools.usrBinEnv
          pkgs.dockerTools.binSh
        ];
        # /data and /tmp are mounted by the pod; these exist so the image also runs alone.
        extraCommands = ''
          mkdir -p data tmp
          chmod 1777 data tmp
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
          ];
          Cmd = [ "/bin/bash" ];
          Labels = {
            "org.opencontainers.image.source" = "https://github.com/nikcani/ci-image";
            "org.opencontainers.image.description" =
              "Forgejo Actions runner with a fixed set of tools, for jobs in host mode";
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
