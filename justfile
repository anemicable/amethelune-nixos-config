# Amethelune NixOS task runner
# Run `just` to list all available recipes.

default:
    @just --list

# Rebuild and switch current host using nh (with clean diff)
switch host=`hostname`:
    nh os switch . --hostname {{host}}

# Test configuration without adding a boot entry
test host=`hostname`:
    nh os test . --hostname {{host}}

# Build configuration without switching
build host=`hostname`:
    nh os build . --hostname {{host}}

# Update all flake inputs
update:
    nix flake update

# Update a single flake input (e.g. `just bump nixpkgs`)
bump input:
    nix flake update {{input}}

# Format all Nix & Markdown files
fmt:
    nix fmt

# Run full flake checks (formatting, linting, eval)
check:
    nix flake check

# Build a throwaway QEMU VM for a host to test changes safely
vm host="moonbox":
    nixos-rebuild build-vm --flake .#{{host}}

# Build the custom Amethelune installer ISO
iso:
    nix build .#nixosConfigurations.iso.config.system.build.isoImage

# Clean old generations and optimise store
clean:
    nh clean all --keep 5

# Detect hardware specs for current machine and write hosts/<host>/specs.nix
detect-specs host=`hostname`:
    bash ./scripts/detect-specs.sh --host {{host}}

# Preview detected hardware specs without writing files
detect-specs-dry host=`hostname`:
    bash ./scripts/detect-specs.sh --host {{host}} --dry-run

# Clone or update wallpapers repo into ~/Pictures/Wallpapers
sync-wallpapers repo="git@github.com:mistflow/amethelune-wallpapers.git":
    if [ -d "$HOME/Pictures/Wallpapers/.git" ]; then git -C "$HOME/Pictures/Wallpapers" pull; else git clone "{{repo}}" "$HOME/Pictures/Wallpapers"; fi

# Show categorized disk usage (e.g. `just disk-usage --details`, `just disk-usage --sudo`)
disk-usage *args:
    bash ./scripts/disk-usage.sh {{args}}

# Explore installed software by category & source (e.g. `just software -i`, `just software --gui`)
software *args:
    @python3 ./scripts/software.py {{args}}
