# Repackages the official VerseMFD AppImage. The app's own source isn't
# published; the GitLab repo only holds the add-ons.
#
# version, url and hash live in sources.json, which the updateScript writes:
#   nix run .#verse-mfd.updateScript            latest release
#   nix run .#verse-mfd.updateScript -- 1.3.1   a specific version
{
  lib,
  appimageTools,
  fetchurl,
  writeShellApplication,
  curl,
  gawk,
  git,
  jq,
  # Extra libraries for the FHS sandbox, e.g. (pkgs: [ pkgs.webkitgtk_4_1 ])
  extraPkgs ? (_: [ ]),
}:

let
  pname = "versemfd";
  source = lib.importJSON ./sources.json;
  inherit (source) version;

  src = fetchurl {
    # The upstream file name has no version in it, so add one for the store path.
    name = "${pname}-${version}-x86_64.AppImage";
    inherit (source) url hash;
  };

  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit
    pname
    version
    src
    extraPkgs
    ;

  extraInstallCommands = ''
    shopt -s nullglob

    desktopFiles=(${contents}/*.desktop)
    if [ "''${#desktopFiles[@]}" -eq 0 ]; then
      echo "versemfd: no .desktop file in the AppImage root" >&2
      exit 1
    fi
    install -Dm444 "''${desktopFiles[0]}" "$out/share/applications/versemfd.desktop"
    sed -i \
      -e 's|^Exec=[^ ]*|Exec=versemfd|' \
      -e '/^TryExec=/d' \
      "$out/share/applications/versemfd.desktop"

    if [ -d ${contents}/usr/share/icons ]; then
      cp -r --no-preserve=mode ${contents}/usr/share/icons "$out/share/icons"
    else
      icons=(${contents}/*.png ${contents}/*.svg)
      for icon in "''${icons[@]}"; do
        install -Dm444 "$icon" "$out/share/pixmaps/$(basename "$icon")"
      done
    fi

    shopt -u nullglob
  '';

  passthru.updateScript = writeShellApplication {
    name = "update-verse-mfd";
    # nix itself comes from the caller's PATH.
    runtimeInputs = [
      curl
      gawk
      git
      jq
    ];
    text = builtins.readFile ./update.sh;
  };

  meta = {
    description = "Star Citizen telemetry as multi-function displays on other monitors, tablets and phones";
    homepage = "https://mfd.verseguide.com";
    downloadPage = "https://gitlab.com/verseguide/VerseMFD/-/releases";
    changelog = "https://gitlab.com/verseguide/VerseMFD/-/blob/main/CHANGELOG.md";
    # The repo's MIT license covers the add-ons; no license found for the app.
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "versemfd";
  };
}
