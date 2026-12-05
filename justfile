set quiet

_list:
    just --list --unsorted

[group('utility')]
fmt:
    nix fmt

[group('utility')]
check:
    nix flake check

[group('utility')]
check-lite:
    nix flake check --no-build

[group('utility')]
check-hash-stability:
    nix run .\#check-hash-stability

[group('utility')]
repair:
    nix-store --verify --check-contents --repair

[group('utility')]
repl host='$(hostname)':
    nh os repl --hostname={{ host }} .

[group('rebuild')]
rebuild mode:
    nh os {{ mode }} .

[group('rebuild')]
switch:
    just rebuild switch

[group('rebuild')]
test:
    just rebuild test

[group('rebuild')]
boot:
    just rebuild boot

[group('rebuild')]
reboot:
    just boot && reboot

[group('remote')]
deploy +hosts: (_deploy 'test' hosts)

[group('remote')]
deploy-switch +hosts: (_deploy 'switch' hosts)

[group('remote')]
deploy-boot +hosts: (_deploy 'boot' hosts)

_deploy mode +hosts:
    for host in {{ hosts }}; do \
        nh os {{ mode }} . --hostname=$host --target-host=deploy@$host --elevation-strategy=passwordless; \
    done

[group('remote')]
install host destination='root@installer':
    nix run .#install-anywhere -- {{ host }} {{ destination }}

[group('sops')]
sops-edit path:
    sops edit {{ path }}

[group('sops')]
sops-set path key:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    "${EDITOR:-vi}" "$tmp"
    key={{ quote(key) }}
    index="[\"${key//\//\"][\"}\"]"
    jq -Rs 'rtrimstr("\n")' "$tmp" \
        | sops set --value-stdin {{ quote(path) }} "$index"

[group('sops')]
sops-update path:
    sops updatekeys {{ path }}

[group('sops')]
sops-update-all:
    find . -type f -name 'secrets.json' -exec sops updatekeys --yes {} \;

[group('sops')]
sops-rotate path:
    sops rotate --in-place {{ path }}

[group('sops')]
sops-rotate-all:
    find . -type f -name 'secrets.json' -exec sops rotate --in-place {} \;
