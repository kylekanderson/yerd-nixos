{
  lib,
  rustPlatform,
  fetchFromGitHub,
  fetchNpmDeps,
  cmake,
  glib-networking,
  gtk3,
  libayatana-appindicator,
  librsvg,
  makeBinaryWrapper,
  nodejs_22,
  npmHooks,
  perl,
  pkg-config,
  webkitgtk_4_1,
  wrapGAppsHook3,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "yerd";
  version = "2.1.2";

  src = fetchFromGitHub {
    owner = "forjedio";
    repo = "yerd";
    tag = "v${finalAttrs.version}";
    hash = "sha256-P04M0RHn221amP3aR2KNfM1QDig6FFu2LkKUcMkqmPw=";
  };

  # Accept a service, a DNS route and a CLI path that the system configuration
  # provides. Upstream only knows the files that `yerd elevate` writes.
  patches = [ ./yerd-declarative-system.patch ];

  postPatch = ''
    # The tray library is opened by name at run time.
    substituteInPlace $cargoDepsCopy/*/libappindicator-sys-*/src/lib.rs \
      --replace-fail libayatana-appindicator3.so.1 \
      ${libayatana-appindicator}/lib/libayatana-appindicator3.so.1
    # Start at login by command name: a store path stops working after an update.
    substituteInPlace $cargoDepsCopy/*/tauri-plugin-autostart-*/src/lib.rs \
      --replace-fail '&current_exe.display().to_string()' '"yerd-gui"'
  '';

  cargoHash = "sha256-KcnROxRxRHzEF6q4k4NH7O6DFZvDemzSXXUWp+DWSVE=";

  npmRoot = "apps/yerd-gui";
  npmDeps = fetchNpmDeps {
    src = "${finalAttrs.src}/apps/yerd-gui";
    hash = "sha256-87WsCw0a2Qoat7vwiW5/eVA6otzq1cuvLT58vgsUrR0=";
  };

  nativeBuildInputs = [
    cmake
    makeBinaryWrapper
    nodejs_22
    npmHooks.npmConfigHook
    perl
    pkg-config
    wrapGAppsHook3
  ];
  buildInputs = [
    glib-networking
    gtk3
    libayatana-appindicator
    librsvg
    webkitgtk_4_1
  ];
  dontUseCmakeConfigure = true;

  # The desktop app embeds the built frontend.
  preBuild = ''
    npm --prefix apps/yerd-gui run build
  '';

  # A plain cargo build needs custom-protocol, or the app loads the dev server.
  cargoBuildFlags = [
    "--package=yerd"
    "--package=yerdd"
    "--package=yerd-helper"
    "--package=yerd-gui"
    "--features=tauri/custom-protocol"
  ];
  # The crates that the patch changes.
  cargoTestFlags = [
    "--package=yerd-platform"
    "--package=yerd-service-ctl"
  ];

  postInstall = ''
    install -Dm644 packaging/arch/yerd-gui.desktop -t $out/share/applications
    for size in 32x32 64x64 128x128; do
      install -Dm644 apps/yerd-gui/src-tauri/icons/$size.png \
        $out/share/icons/hicolor/$size/apps/yerd-gui.png
    done
    install -Dm644 apps/yerd-gui/src-tauri/icons/128x128@2x.png \
      $out/share/icons/hicolor/256x256/apps/yerd-gui.png
  '';

  # Wrap only the app: Yerd finds its daemon by the process name `yerdd`.
  dontWrapGApps = true;
  postFixup = ''
    wrapProgram $out/bin/yerd-gui "''${gappsWrapperArgs[@]}"
  '';

  meta = {
    description = "Local PHP development environment: daemon, CLI and desktop app";
    homepage = "https://yerd.app";
    changelog = "https://github.com/forjedio/yerd/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "yerd";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
