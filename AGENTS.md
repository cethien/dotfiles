# Repository Context (`cethien/dotfiles`)

## Architecture & Directory Layout
- `clients/`: NixOS & Home Manager configurations for desktop/laptop clients (Tower, HP Laptop, TMS).
- `hosts/`: Server/homelab NixOS configs (e.g. `hosts/homelab/`, shared host modules in `hosts/_common/`).
- `modules/`: Shared NixOS and Home Manager modules imported across clients and hosts (`modules/default.nix` defines the shared `cethien` user).
- `packages/`: Custom Nix derivations/packages.
- `.github/`: Automated flake update workflows and CI checks.

## Nix & Package Conventions
- **Stable/Unstable Mix:** Base system and NixOS/Home Manager modules stay on **stable `nixpkgs`**. Individual fast-moving apps/binaries are pulled from **`pkgs-unstable`**. Always follow this pattern when adding new packages.
- **Home Manager First:** Prefer Home Manager modules/user services for user-level desktop apps and daemons (Hyprland environment) over system-wide NixOS services unless hardware/root access is required.
- **Formatting & Linting:** Check `.lefthook.yml` for pre-commit hooks/linters before finishing changes.

## Secrets (`sops-nix`)
- Encrypted secrets live in `secrets.enc.yml` (configured via `.sops.yaml`).
- Never read or output decrypted secret contents.
- Reference secrets declaratively via `sops.secrets.<name>.path` and instruct the user which secret key name to add to `secrets.enc.yml`.

## Git & Execution Guardrails
- **Never commit or push:** Leave changes unstaged or stage them (`git add`) for user review, but **never** run `git commit` or `git push`.
- **Never run deploy/switch commands:** Do **not** run `doot` deployment commands (`doot deploy`, `doot install-nixos`, etc.) or `nixos-rebuild switch`—the user executes all deployments manually.
- **Validation:** Only run safe, local dry-run/build checks (e.g. `nix flake check` or `nixos-rebuild build --flake .#<host>`) if needed to verify Nix syntax.

