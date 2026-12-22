#!/usr/bin/env bash
set -euo pipefail

output=$(mktemp)
trap 'rm -f "$output"' EXIT
for branch in testing main; do
  : > "$output"
  IMAGE_NAME=AeroCore-OS GITHUB_REF_NAME="$branch" GITHUB_OUTPUT="$output" \
    .github/scripts/prepare-live-iso-matrix.sh
  matrix=$(sed -n 's/^matrix=//p' "$output")
  if [[ "$branch" == testing ]]; then
    jq -e '[.include[].image] == ["aerocore-os", "aerocore-os-nvidia", "aerocore-os-desktop", "aerocore-os-desktop-nvidia-open", "aerocore-os-desktop-nvidia"]' <<< "$matrix" > /dev/null
  else
    jq -e '[.include[].image] == ["aerocore-os"]' <<< "$matrix" > /dev/null
  fi
done
