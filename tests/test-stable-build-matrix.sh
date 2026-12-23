#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="$(mktemp -d -t aerocore-stable-matrix.XXXXXXXXXX)"
trap 'rm -rf "$test_root"' EXIT
cat > "$test_root/sudo" <<'MOCK'
#!/usr/bin/env bash
printf '45\n'
MOCK
cat > "$test_root/skopeo" <<'MOCK'
#!/usr/bin/env bash
printf '{"Tags":[]}\n'
MOCK
chmod +x "$test_root/sudo" "$test_root/skopeo"
PATH="$test_root:$PATH" IMAGE_NAME=aerocore-os IMAGE_REGISTRY=ghcr.io/aerocore-io \
  GITHUB_REF_NAME=main GITHUB_OUTPUT="$test_root/output" \
  bash "$repo_root/.github/scripts/prepare-build-matrix.sh"
matrix=$(sed -n 's/^matrix=//p' "$test_root/output")
jq -e '[.include[].image] == ["aerocore-os", "aerocore-os-nvidia", "aerocore-os-desktop", "aerocore-os-desktop-nvidia-open", "aerocore-os-desktop-nvidia"]' <<< "$matrix" >/dev/null
grep -Fxq 'image_branch=stable' "$test_root/output"
