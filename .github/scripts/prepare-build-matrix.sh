#!/usr/bin/env bash
set -euo pipefail

# All variants track the same upstream release.
upstream_version=45.20261221
primary_image="${IMAGE_NAME,,}"
registry="${IMAGE_REGISTRY,,}"
if [[ "$GITHUB_REF_NAME" == unstable ]]; then
  base_image="ghcr.io/ublue-os/bazzite-deck:stable-${upstream_version}"
  fedora_version=${upstream_version%%.*}
  version_base=$upstream_version
else
  base_image="${BASE_IMAGE_VAR:-ghcr.io/ublue-os/bazzite-deck:stable-${upstream_version}}"
  # Preserve the existing Fedora version and build date convention for other branches.
  fedora_version=$(sudo podman run --pull=always --rm --entrypoint /usr/bin/rpm "$base_image" -E %fedora)
  version_base="${fedora_version}.$(date +%Y%m%d)"
fi

if [[ -n "${NVIDIA_BASE_IMAGE_VAR:-}" ]]; then
  nvidia_base=$NVIDIA_BASE_IMAGE_VAR
elif [[ "$base_image" == ghcr.io/ublue-os/bazzite-deck:* && "$base_image" != *@* ]]; then
  nvidia_base="${base_image/\/bazzite-deck:/\/bazzite-deck-nvidia:}"
else
  echo "Set NVIDIA_BASE_IMAGE to the matching NVIDIA image for ${base_image}" >&2
  exit 1
fi
matrix=$(jq -cn --arg image "$primary_image" --arg base "$base_image" --arg nvidia "$nvidia_base" \
  '{include: [{variant:"default",flavor:"deck",image:$image,base_image:$base},
              {variant:"nvidia",flavor:"deck",image:"aerocore-os-nvidia",base_image:$nvidia}]}')

# Keep the desktop variants on the same upstream release as Deck.
desktop_image=""
desktop_nvidia_image=""
desktop_legacy_image=""
if [[ "$GITHUB_REF_NAME" == unstable || "$GITHUB_REF_NAME" == testing || "$GITHUB_REF_NAME" == main ]]; then
  desktop_image=aerocore-os-desktop
  desktop_nvidia_image=aerocore-os-desktop-nvidia-open
  desktop_legacy_image=aerocore-os-desktop-nvidia
  matrix=$(jq -c --arg desktop "$desktop_image" --arg nvidia "$desktop_nvidia_image" --arg legacy "$desktop_legacy_image" \
    --arg base "ghcr.io/ublue-os/bazzite:stable-${upstream_version}" \
    --arg nvidia_base "ghcr.io/ublue-os/bazzite-nvidia-open:stable-${upstream_version}" \
    --arg legacy_base "ghcr.io/ublue-os/bazzite-nvidia:stable-${upstream_version}" \
    '.include += [{variant:"desktop",flavor:"desktop",image:$desktop,base_image:$base},
                  {variant:"desktop-nvidia-open",flavor:"desktop",image:$nvidia,base_image:$nvidia_base},
                  {variant:"desktop-nvidia",flavor:"desktop",image:$legacy,base_image:$legacy_base}]' <<< "$matrix")
fi

case "$GITHUB_REF_NAME" in
  unstable) branch=unstable; prefix=Unstable ;;
  testing-candidate) branch=testing-candidate; prefix='Testing candidate' ;;
  testing) branch=testing; prefix=Testing ;;
  *) branch=stable; prefix=Stable ;;
esac
if [[ "$branch" == stable ]]; then
  version_tag=$version_base
else
  version_tag="${branch}-${version_base}"
fi

# Select one version for the whole matrix, including reruns on the same day.
declare -A existing_tags=()
while IFS= read -r image; do
  if tags=$(skopeo list-tags "docker://${registry}/${image}" 2>&1); then
    while IFS= read -r tag; do existing_tags["$tag"]=1; done < <(jq -r '.Tags[]?' <<< "$tags")
  else
    # GHCR can report a missing package as denied before its first push.
    if [[ "$image" == "$primary_image" || ! "$tags" =~ (name[[:space:]]unknown|manifest[[:space:]]unknown|404|403|denied|unauthorized) ]]; then
      echo "Could not list tags for ${registry}/${image}: ${tags}" >&2
      exit 1
    fi
  fi
done < <(jq -r '.include[].image' <<< "$matrix")
base_tag=$version_tag
build=1
while [[ -n "${existing_tags[$version_tag]+present}" ]]; do
  version_tag="${base_tag}.${build}"
  ((build+=1))
done

pretty_base=${version_tag#"${branch}-"}
version_pretty="${prefix} (F${pretty_base})"
if [[ "$branch" == stable ]]; then
  default_tag=stable
  aliases="${version_tag} stable-${version_tag} latest stable stable-${fedora_version}"
else
  default_tag=$branch
  aliases="${version_tag} ${branch} ${branch}-${fedora_version}"
fi
{
  echo "matrix=$matrix"
  echo "version_tag=$version_tag"
  echo "version_pretty=$version_pretty"
  echo "image_branch=$branch"
  echo "default_tag=$default_tag"
  echo "aliases=$aliases"
  echo "desktop_image_name=$desktop_image"
  echo "desktop_nvidia_image_name=$desktop_nvidia_image"
  echo "desktop_legacy_image_name=$desktop_legacy_image"
} >> "$GITHUB_OUTPUT"
