#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="$(mktemp -d -t aerocore-plasma-branding.XXXXXXXXXX)"
trap 'rm -rf "${test_root}"' EXIT

for theme in com.valve.vapor.desktop com.valve.vgui.desktop; do
  contents="${test_root}/usr/share/plasma/look-and-feel/${theme}/contents"
  mkdir -p "${contents}/splash/images" "${contents}/plasmoidsetupscripts"
  printf 'upstream logo\n' > "${contents}/splash/images/upstream.svgz"
  ln -s upstream.svgz "${contents}/splash/images/bazzite_logo.svgz"
  printf 'upstream wallpaper\n' > "${contents}/plasmoidsetupscripts/org.kde.plasma.folder.js"
done

bash "${repo_root}/build_files/install-plasma-branding.sh" "${repo_root}/system_files" "${test_root}"
for theme in com.valve.vapor.desktop com.valve.vgui.desktop; do
  relative="usr/share/plasma/look-and-feel/${theme}/contents"
  for asset in splash/images/bazzite_logo.svgz plasmoidsetupscripts/org.kde.plasma.folder.js; do
    test ! -L "${test_root}/${relative}/${asset}"
    cmp "${repo_root}/system_files/${relative}/${asset}" "${test_root}/${relative}/${asset}"
  done
  grep -Fq '/usr/share/wallpapers/aerocore-wallpaper.jxl' \
    "${test_root}/${relative}/plasmoidsetupscripts/org.kde.plasma.folder.js"
  test "$(cat "${test_root}/${relative}/splash/images/upstream.svgz")" = 'upstream logo'
done

# Both image builders must use the shared installation step.
grep -Fq '/ctx/install-plasma-branding.sh /ctx/system_files' "${repo_root}/build_files/build.sh"
grep -Fq '/src/build_files/install-plasma-branding.sh /src/system_files' "${repo_root}/installer/build.sh"
echo 'Plasma branding fixture passed'
