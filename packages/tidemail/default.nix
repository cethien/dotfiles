{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule rec {
  pname = "tidemail";
  version = "1.11.0";

  src = fetchFromGitHub {
    owner = "allisonhere";
    repo = "tidemail";
    tag = "v${version}";
    hash = "sha256-YNwzFqotWKwBsD6azT0QnFolEiTxjvjEmFxYRc5zcsQ=";
  };

  vendorHash = "sha256-Ku3EWZ70b950XbJuDTvOOXF32Upk0CkbmiezXWuipoU=";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  # Tests depend on host tools/browser integration not present in the sandbox.
  doCheck = false;

  meta = {
    description = "Keyboard-first terminal email client";
    homepage = "https://github.com/allisonhere/tidemail";
    changelog = "https://github.com/allisonhere/tidemail/releases/tag/v${version}";
    license = lib.licenses.mit;
    mainProgram = "tidemail";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
