#!/usr/bin/env bash

set -euo pipefail

source_root="${1:?Expected system_files directory}"
target_root="${2:-/}"

# Both Bazzite desktop and Deck images use these Plasma themes. Replace the
# exact paths: the upstream splash image can be a symlink to another asset.
for theme in com.valve.vapor.desktop com.valve.vgui.desktop; do
  relative_dir="usr/share/plasma/look-and-feel/${theme}/contents"
  for asset in splash/images/bazzite_logo.svgz plasmoidsetupscripts/org.kde.plasma.folder.js; do
    source_file="${source_root}/${relative_dir}/${asset}"
    target_file="${target_root%/}/${relative_dir}/${asset}"
    if [[ ! -d "${target_root%/}/${relative_dir}" ]]; then
      echo "Missing expected Plasma theme: ${theme}" >&2
      exit 1
    fi
    rm -f -- "${target_file}"
    install -Dm0644 -- "${source_file}" "${target_file}"
  done
done
