# yerd-nixos

[Yerd](https://yerd.app) for NixOS. Yerd is a local PHP development environment:
each project gets a `.test` domain with trusted HTTPS and its own PHP version.
It runs native processes and does not use containers.

This flake contains a package, built from source, and a NixOS module. It is a
community project. The Yerd team does not maintain it.

## Why a module is necessary

On other systems, `sudo yerd elevate` writes to `/etc` and to the Yerd binary.
NixOS manages both, so the module supplies the same settings:

| `yerd elevate` | This module |
|---|---|
| Trusts the Yerd CA | `security.pki` |
| Routes `*.test` to Yerd | A `systemd-resolved` DNS delegate |
| Permits ports 80 and 443 | `net.ipv4.ip_unprivileged_port_start` |

The module also:

- Starts Yerd as a systemd user service.
- Adds the commands that Yerd manages to the `PATH` of each user.
- Enables `nix-ld`, because Yerd downloads prebuilt PHP, Node and databases.
- Supplies `/etc/ssl/openssl.cnf`, because the prebuilt PHP cannot create keys
  without it.

**Caution:** The port setting applies to all users. Each user can then listen on
port 80 and higher.

## Install

You need a NixOS release that has the option `services.resolved.dnsDelegates`.
The tests use `nixos-unstable`.

1. Add the flake to your inputs, and add the module to your system:

   ```nix
   {
     inputs = {
       nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
       yerd-nixos = {
         url = "github:kylekanderson/yerd-nixos";
         inputs.nixpkgs.follows = "nixpkgs";
       };
     };

     outputs =
       { nixpkgs, yerd-nixos, ... }:
       {
         nixosConfigurations.my-machine = nixpkgs.lib.nixosSystem {
           modules = [
             ./configuration.nix
             yerd-nixos.nixosModules.default
             { programs.yerd.enable = true; }
           ];
         };
       };
   }
   ```

2. Rebuild the system. Then start the daemon, which creates your CA:

   ```sh
   systemctl --user start yerd
   ```

3. Copy the **public** certificate into your configuration. Do not copy
   `ca.key.pem`, because each user can read the Nix store.

   ```sh
   cp ~/.local/share/yerd/ca.cert.pem /path/to/your/configuration/yerd-CA.crt
   ```

   ```nix
   programs.yerd.caCertificate = ./yerd-CA.crt;
   ```

   If your configuration is in a Git repository, run `git add` on the file.

4. Rebuild the system again. Then add the CA to your browsers:

   ```sh
   sudo yerd elevate trust
   ```

5. Log out, then log in again. Your `PATH` then has the commands that Yerd
   manages (`php`, `composer` and `node`).

6. Install PHP and add your projects:

   ```sh
   yerd install php 8.4
   yerd park ~/Projects
   yerd doctor
   ```

## Options

| Option | Default | Description |
|---|---|---|
| `programs.yerd.enable` | `false` | Installs and starts Yerd. |
| `programs.yerd.package` | this flake | The package to use. |
| `programs.yerd.caCertificate` | `null` | The public CA certificate that the system trusts. |
| `programs.yerd.tld` | `"test"` | The domain of the sites. It must match `tld` in `yerd.toml`. |
| `programs.yerd.dnsPort` | `1053` | The DNS port. It must match `dns_port` in `yerd.toml`. |

To keep Yerd in operation after you log out, set
`users.users.<name>.linger = true`.

## Updates

- **Yerd:** Run `nix flake update yerd-nixos`, then rebuild the system. Run
  `systemctl --user restart yerd`. Do not use `yerd update` for Yerd itself.
- **After version 2.1.1:** If you used the switch "Run the Yerd daemon at login"
  in the app, a link in your home directory keeps the old daemon in use. If
  `~/.config/systemd/user/yerd.service` is a link to `/nix/store`, remove it:

  ```sh
  rm ~/.config/systemd/user/yerd.service
  rm -f ~/.config/systemd/user/default.target.wants/yerd.service
  systemctl --user daemon-reload
  systemctl --user restart yerd
  ```

- **PHP, Node and databases:** Yerd updates these. They are in your home
  directory, so a NixOS rollback does not change them.

## Limits

- The tests run on `x86_64-linux`. The `aarch64-linux` package is not tested.
- Do not use `yerd daemon install` or `systemctl --user enable yerd`. They create
  the link that "Updates" describes. The module already starts the daemon.
- `yerd unelevate` cannot remove the settings of this module. Remove them from
  your configuration.
- If you change the domain in Yerd, change `programs.yerd.tld` also.

## Development

`nix flake check` builds the package and starts a clean NixOS virtual machine.
The test checks the service, the ports, DNS, the CA and the certificate of a
site. The machine has no network, so the test does not install PHP.

A GitHub job looks for a new Yerd release each day. It updates the version and
the hashes, runs the check, and opens a pull request with the result.

## License

MIT, the same as Yerd.
