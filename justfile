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
