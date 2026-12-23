#!/usr/bin/env bash
set -euo pipefail

primary_image="${IMAGE_NAME,,}"
matrix=$(jq -cn --arg image "$primary_image" '{include: [{image: $image}]}')
if [[ "$GITHUB_REF_NAME" == testing || "$GITHUB_REF_NAME" == main ]]; then
  matrix=$(jq -c '.include += [{image:"aerocore-os-nvidia"},
    {image:"aerocore-os-desktop"}, {image:"aerocore-os-desktop-nvidia-open"},
    {image:"aerocore-os-desktop-nvidia"}]' <<< "$matrix")
fi
echo "matrix=$matrix" >> "$GITHUB_OUTPUT"
