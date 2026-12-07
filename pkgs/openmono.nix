{ lib, stdenvNoCC, fetchzip }:
# OpenMono (https://openmono.com), the Nerd Font build: family "OpenMono Nerd".
# Not in nixpkgs. Bump with:
#   bump version, set hash = lib.fakeHash, build, paste the "got:" hash
stdenvNoCC.mkDerivation rec {
  pname = "openmono-nerd";
  version = "1.001";

  src = fetchzip {
    url = "https://github.com/anomalyco/openmono/releases/download/v${version}/OpenMonoNerd-${version}.zip";
    hash = "sha256-amkYYg7UxD2c70KpXrFATAtILtQ1RGYH+9dMOd/3x9w=";
  };

  installPhase = ''
    runHook preInstall
    install -Dm644 ttf/*.ttf -t $out/share/fonts/truetype
    runHook postInstall
  '';

  meta = {
    description = "OpenMono monospace font, patched with Nerd Font glyphs";
    homepage = "https://openmono.com";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
