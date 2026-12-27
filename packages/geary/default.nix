{
  lib,
  fetchurl,
  gcr_3,
  gcr_4,
  libpeas,
  libpeas2,
  geary,
}: let
  version = "51.0";
in
  # nixpkgs still ships Geary 46.0; 51.0 switches plugins to libpeas-2 and
  # crypto to gcr-4/gck-2 (both provided by gcr_4).
  geary.overrideAttrs (old: {
    inherit version;

    src = fetchurl {
      url = "mirror://gnome/sources/geary/${lib.versions.major version}/geary-${version}.tar.xz";
      hash = "sha256-It3UAwdrG4BltQnkNGBGoXVytG+/bfbupbeLTGo9brM=";
    };

    buildInputs =
      (lib.filter (p: p != gcr_3 && p != libpeas) old.buildInputs)
      ++ [
        gcr_4
        libpeas2
      ];

    postPatch = ''
      chmod +x build-aux/git_version.py
      patchShebangs build-aux/git_version.py

      chmod +x desktop/geary-attach
    '';

    meta.changelog = "https://gitlab.gnome.org/GNOME/geary/-/blob/${version}/NEWS?ref_type=tags";
  })
