# Yerd (https://yerd.app): local PHP sites on *.test, as native processes. This
# module replaces `sudo yerd elevate`, which writes to paths that NixOS manages.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.yerd;
in
{
  # Nixpkgs can get a module with the same options. This one then replaces it.
  disabledModules = [ "programs/yerd.nix" ];

  options.programs.yerd = {
    enable = lib.mkEnableOption "Yerd, a local PHP development environment";

    package = lib.mkPackageOption pkgs "yerd" { };

    tld = lib.mkOption {
      type = lib.types.str;
      default = "test";
      description = "Top-level domain of the sites. It must match `tld` in `yerd.toml`.";
    };

    dnsPort = lib.mkOption {
      type = lib.types.port;
      default = 1053;
      description = "Port of Yerd's DNS responder. It must match `dns_port` in `yerd.toml`.";
    };

    caCertificate = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = lib.literalExpression "./yerd-CA.crt";
      description = ''
        Public certificate of the local CA, which the system then trusts. The
        daemon creates it on its first start: copy
        `~/.local/share/yerd/ca.cert.pem` into your configuration. Never copy
        the private key.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    # The commands that Yerd manages: php, composer and node.
    environment.extraInit = ''
      export PATH="$HOME/.local/share/yerd/bin:$PATH"
    '';

    # Yerd downloads prebuilt PHP, Node and database binaries.
    programs.nix-ld.enable = true;

    # The daemon has no root rights, and it listens on ports 80 and 443.
    boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = lib.mkDefault 80;

    # Send only the sites to Yerd. Other names still resolve when it is stopped.
    services.resolved = {
      enable = true;
      # Yerd looks for this file name to report that the resolver is installed.
      dnsDelegates."yerd-${cfg.tld}".Delegate = {
        DNS = "127.0.0.1:${toString cfg.dnsPort}";
        Domains = [ "~${cfg.tld}" ];
      };
    };

    security.pki.certificateFiles = lib.optional (cfg.caCertificate != null) cfg.caCertificate;
    # The prebuilt PHP cannot create keys (passkeys, for example) without it.
    environment.etc."ssl/openssl.cnf".source = lib.mkDefault "${pkgs.openssl.out}/etc/ssl/openssl.cnf";

    # Earlier versions of this module put the certificate here. NixOS keeps the
    # empty directory, and Yerd ignores the system's CA bundle while it exists.
    # `r` removes the directory only if it is empty.
    systemd.tmpfiles.rules = [ "r /etc/ca-certificates/trust-source/anchors" ];

    systemd.user.services.yerd = {
      description = "Yerd local PHP development daemon";
      wantedBy = [ "default.target" ];
      unitConfig.ConditionUser = "!@system"; # not for the login screen
      environment = {
        # The php and node commands link to this path, so it must not change
        # when the package does.
        YERD_CLI = "/run/current-system/sw/bin/yerd";
        # Sites and tools run programs of the user. certutil adds the CA to the
        # browsers.
        PATH = lib.mkForce (
          lib.concatStringsSep ":" [
            (lib.makeBinPath [ pkgs.nssTools ])
            "%h/.local/share/yerd/bin" # php, node and composer
            "/run/wrappers/bin"
            "/etc/profiles/per-user/%u/bin"
            "/run/current-system/sw/bin"
          ]
        );
      };
      serviceConfig = {
        ExecStart = "${lib.getExe' cfg.package "yerdd"} serve";
        Restart = "on-failure";
      };
    };
  };
}
