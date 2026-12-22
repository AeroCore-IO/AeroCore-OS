#!/bin/bash

set -ouex pipefail

case "${IMAGE_FLAVOR:-deck}:${BASE_IMAGE:-}" in
  deck:ghcr.io/ublue-os/bazzite-deck:* | deck:ghcr.io/ublue-os/bazzite-deck@* | \
  deck:ghcr.io/ublue-os/bazzite-deck-nvidia:* | deck:ghcr.io/ublue-os/bazzite-deck-nvidia@* | \
  desktop:ghcr.io/ublue-os/bazzite:* | desktop:ghcr.io/ublue-os/bazzite@* | \
  desktop:ghcr.io/ublue-os/bazzite-nvidia-open:* | desktop:ghcr.io/ublue-os/bazzite-nvidia-open@* | \
  desktop:ghcr.io/ublue-os/bazzite-nvidia:* | desktop:ghcr.io/ublue-os/bazzite-nvidia@*)
    ;;
  *)
    echo "Unexpected Bazzite base for ${IMAGE_FLAVOR:-deck}: ${BASE_IMAGE:-<unset>}" >&2
    exit 1
    ;;
esac

if [[ "${IMAGE_FLAVOR:-deck}" == desktop ]]; then
  case "${IMAGE_NAME:-}:${BASE_IMAGE}" in
    aerocore-os-desktop:ghcr.io/ublue-os/bazzite:* | \
    aerocore-os-desktop:ghcr.io/ublue-os/bazzite@* | \
    aerocore-os-desktop-nvidia-open:ghcr.io/ublue-os/bazzite-nvidia-open:* | \
    aerocore-os-desktop-nvidia-open:ghcr.io/ublue-os/bazzite-nvidia-open@* | \
    aerocore-os-desktop-nvidia:ghcr.io/ublue-os/bazzite-nvidia:* | \
    aerocore-os-desktop-nvidia:ghcr.io/ublue-os/bazzite-nvidia@*) ;;
    *)
      echo "Desktop image name does not match its base: ${IMAGE_NAME:-<unset>} / ${BASE_IMAGE}" >&2
      exit 1
      ;;
  esac
fi

# Desktop images share branding and Booster files with Deck images, but do
# not install Deck session assets or compatibility hooks.
if [[ "${IMAGE_FLAVOR:-deck}" == desktop ]]; then
  tar -C /ctx/system_files \
    --exclude='./usr/lib/tmpfiles.d/aerocore-deck-compat.conf' \
    --exclude='./usr/libexec/ogc/os-update' \
    --exclude='./usr/share/plasma/look-and-feel/com.valve.*' \
    --exclude='./usr/share/ublue-os/bazzite/*.webm' \
    --exclude='./usr/share/ublue-os/just/92-aerocore-decky-mirror.just' \
    -cf - . | tar -C / -xf -
else
  cp -avf "/ctx/system_files"/. /
fi

# Apply configured Flatpak mirrors to existing installations as well as new
# remotes created from flathub.flatpakrepo during first boot.
systemctl enable aerocore-flatpak-mirror.service

if [[ "${IMAGE_FLAVOR:-deck}" == deck ]]; then
  # Keep Bazzite's game mode news hook unchanged; select the matching feed branch.
  NEWS_HOOK_CONFIG=/etc/gamemode-news-hook.conf
  if [[ ! -f "${NEWS_HOOK_CONFIG}" ]]; then
    echo "Unable to locate game mode news hook config: ${NEWS_HOOK_CONFIG}" >&2
    exit 1
  fi
  NEWS_BRANCH="${IMAGE_BRANCH:-stable}"
  case "${NEWS_BRANCH}" in
    testing|unstable) ;;
    *) NEWS_BRANCH=stable ;;
  esac
  NEWS_FEED_URL="https://git.mirror.aerocore.com.cn/AeroCore-IO/aerocore-os-gamemode-news/plain/announcements.json?h=${NEWS_BRANCH}"
  sed -i \
    "s|^github = .*|github = ${NEWS_FEED_URL}|" \
    "${NEWS_HOOK_CONFIG}"
  grep -Fxq \
    "github = ${NEWS_FEED_URL}" \
    "${NEWS_HOOK_CONFIG}"

  # Bazzite's Kinoite/Plasma desktop shortcut used to start a privileged
  # return-to-gamemode.service.  Current Bazzite invokes the user-session entry
  # point directly; keep the shortcut correct when the base image still ships
  # the legacy Exec= line.
  RETURN_TO_GAMING_DESKTOP="/etc/skel/Desktop/Return.desktop"
  if [[ -f "${RETURN_TO_GAMING_DESKTOP}" ]]; then
    sed -i 's|^Exec=.*|Exec=/usr/bin/return-to-gamemode|' "${RETURN_TO_GAMING_DESKTOP}"
  fi

  # ujust loads explicit imports, not every fragment in the just/ directory.
  # Preserve upstream recipes and register our overlay after copying its files.
  AEROCORE_DECKY_IMPORT='import "/usr/share/ublue-os/just/92-aerocore-decky-mirror.just"'
  if ! grep -Fxq "${AEROCORE_DECKY_IMPORT}" /usr/share/ublue-os/justfile; then
    printf '\n%s\n' "${AEROCORE_DECKY_IMPORT}" >> /usr/share/ublue-os/justfile
  fi
  # Fail the image build if the public entry point cannot resolve the recipe.
  ujust --show setup-decky-mirror >/dev/null

fi

install_regular_file() {
  local source_file="$1"
  local destination_file="$2"

  # Several Bazzite branding paths are symlinks.  cp follows an existing
  # destination symlink, which leaves the name Plasma resolves untouched.
  # Replace the link itself so the final immutable image owns this exact path.
  rm -f -- "${destination_file}"
  install -Dm0644 -- "${source_file}" "${destination_file}"
}

# KDE's Deck presets use distributor-logo-steamdeck.svg for the Kickoff
# launcher.  In the Bazzite base image that name (and the related aliases)
# may already exist as links to the upstream distributor-logo.svg.  Install
# the AeroCore asset explicitly after the general overlay so the final image
# cannot silently retain the upstream Bazzite logo.
AEROCORE_DISTRIBUTOR_LOGO="/ctx/system_files/usr/share/icons/hicolor/scalable/places/distributor-logo.svg"
AEROCORE_ICON_DIR="/usr/share/icons/hicolor/scalable/places"
mkdir -p "${AEROCORE_ICON_DIR}"
for icon_name in \
  distributor-logo.svg \
  distributor-logo-steamdeck.svg \
  bazzite-logo.svg \
  start-here.svg; do
  install_regular_file "${AEROCORE_DISTRIBUTOR_LOGO}" "${AEROCORE_ICON_DIR}/${icon_name}"
done

# Use a downstream-specific, non-upstream icon name for Plasma's launcher.
install_regular_file \
  "/ctx/system_files/usr/share/pixmaps/bazzite-logo-le.svg" \
  "/usr/share/icons/hicolor/scalable/apps/aerocore-logo.svg"

# KDE's About System KCM loads this path from kcm-about-distrorc.  The base
# image may provide it as a symlink, so replace the directory entry itself or
# the KCM can continue rendering the upstream Bazzite logo.
install_regular_file \
  "/ctx/system_files/usr/share/pixmaps/system-logo-white.png" \
  "/usr/share/pixmaps/system-logo-white.png"

if [[ "${IMAGE_FLAVOR:-deck}" == deck ]]; then
  # Game Mode's Vapor splash asset is an upstream symlink on current Bazzite
  # images, while VGUI is a regular file.  Replace both exact paths explicitly.
  for look_and_feel in com.valve.vapor.desktop com.valve.vgui.desktop; do
    install_regular_file \
      "/ctx/system_files/usr/share/plasma/look-and-feel/${look_and_feel}/contents/splash/images/bazzite_logo.svgz" \
      "/usr/share/plasma/look-and-feel/${look_and_feel}/contents/splash/images/bazzite_logo.svgz"
  done

  # Steam's Game Mode transitions load these four assets directly.  They are
  # symlinks in some upstream layers, so replace their directory entries just
  # like the Plasma splash assets above.
  for animation in \
    bazzite.webm \
    bazzite-oled.webm \
    bazzite-suspend.webm \
    bazzite-suspend-oled.webm; do
    install_regular_file \
      "/ctx/system_files/usr/share/ublue-os/bazzite/${animation}" \
      "/usr/share/ublue-os/bazzite/${animation}"
  done

fi

gtk-update-icon-cache -f /usr/share/icons/hicolor || true

# The Plasma launcher resolves the standard start-here name from both scalable
# and per-size places directories.  Populate every existing Bazzite icon size
# in the installed payload, not only in the live installer image.
for icon_dir in /usr/share/icons/hicolor/*; do
  [[ -d "${icon_dir}" ]] || continue
  source_icon="${icon_dir}/bazzite-logo-icon.png"
  if [[ -f "${source_icon}" ]]; then
    mkdir -p "${icon_dir}/apps" "${icon_dir}/places"
    cp -f "${source_icon}" "${icon_dir}/places/start-here.png"
    cp -f "${source_icon}" "${icon_dir}/apps/fedora-logo-icon.png"
  fi
done

if ! cmp -s "${AEROCORE_DISTRIBUTOR_LOGO}" "${AEROCORE_ICON_DIR}/distributor-logo.svg"; then
  echo "AeroCore distributor logo was not installed into the image" >&2
  exit 1
fi

if [[ "${IMAGE_FLAVOR:-deck}" == deck ]]; then
  # Default HDMI-CEC to putting the TV into standby when the system sleeps.
  # `ujust toggle-cec-sleep enable` changes this same setting at runtime.  Keep
  # the default in the base image's config so users do not need to run the
  # command manually after a fresh install; the runtime command can still
  # change it later.
  CEC_CONFIG=/etc/default/cec-control
  if [[ -f "${CEC_CONFIG}" ]]; then
    if grep -q '^CEC_ONSLEEP_STANDBY=' "${CEC_CONFIG}"; then
      sed -i 's/^CEC_ONSLEEP_STANDBY=.*/CEC_ONSLEEP_STANDBY=true/' "${CEC_CONFIG}"
    else
      printf '%s\n' 'CEC_ONSLEEP_STANDBY=true' >> "${CEC_CONFIG}"
    fi
  fi

else
  # Desktop systems do not use the handheld / HTPC edition label.
  sed -i 's/^Variant=.*/Variant=Desktop Edition/' \
    /etc/xdg/kcm-about-distrorc \
    /usr/share/aerocore/desktop-branding/kcm-about-distrorc
  mkdir -p /usr/share/backgrounds
  ln -sfn /usr/share/wallpapers/aerocore-wallpaper.jxl /usr/share/backgrounds/default.jxl
  ln -sfn /usr/share/wallpapers/aerocore-wallpaper.jxl /usr/share/backgrounds/default-dark.jxl
fi

configure_mirrors() {
mkdir -p /etc/environment.d

if [[ -n "${FLATPAK_REMOTE_URL:-}" || -n "${HOMEBREW_BOTTLE_DOMAIN:-}" || -n "${HOMEBREW_API_DOMAIN:-}" ]]; then
  : > /etc/environment.d/99-aerocore-mirrors.conf
fi

if [[ -n "${FLATPAK_REMOTE_URL:-}" ]]; then
  printf '%s\n' "FLATPAK_REMOTE_URL=${FLATPAK_REMOTE_URL}" >> /etc/environment.d/99-aerocore-mirrors.conf
  mirror_utils=/usr/libexec/bazzite-mirror-utils.sh
  flatpak_repo=/etc/flatpak/remotes.d/flathub.flatpakrepo
  expected_flatpak_url="${FLATPAK_REMOTE_URL%/}/"
  mirror_updated=false

  if [[ -r "${mirror_utils}" ]] && bash "${mirror_utils}" update_flathub_repo_url "${FLATPAK_REMOTE_URL}"; then
    mirror_updated=true
  fi

  # Keep mirror configuration best-effort. If Bazzite's helper is absent or
  # cannot update the definition, update its Url field directly as a fallback.
  if [[ "${mirror_updated}" != true && -w "${flatpak_repo}" ]]; then
    temp_repo="$(mktemp)"
    if awk -v url="${expected_flatpak_url}" '
      BEGIN { updated = 0 }
      /^Url=/ { print "Url=" url; updated = 1; next }
      { print }
      END { if (!updated) print "Url=" url }
    ' "${flatpak_repo}" > "${temp_repo}" && mv "${temp_repo}" "${flatpak_repo}"; then
      mirror_updated=true
    else
      rm -f "${temp_repo}"
    fi
  fi

  if [[ "${mirror_updated}" == true ]]; then
    echo "Configured Flathub mirror: ${expected_flatpak_url}"
  else
    echo "Warning: could not configure Flathub mirror ${expected_flatpak_url}; keeping the existing repo definition." >&2
  fi
fi

if [[ -n "${HOMEBREW_BOTTLE_DOMAIN:-}" || -n "${HOMEBREW_API_DOMAIN:-}" ]]; then
  mkdir -p /etc/skel/.config/environment.d
  : > /etc/skel/.config/environment.d/99-aerocore-mirrors.conf
fi

if [[ -n "${HOMEBREW_BOTTLE_DOMAIN:-}" ]]; then
  printf '%s\n' "HOMEBREW_BOTTLE_DOMAIN=${HOMEBREW_BOTTLE_DOMAIN}" | tee -a /etc/environment.d/99-aerocore-mirrors.conf /etc/skel/.config/environment.d/99-aerocore-mirrors.conf >/dev/null
fi

if [[ -n "${HOMEBREW_API_DOMAIN:-}" ]]; then
  printf '%s\n' "HOMEBREW_API_DOMAIN=${HOMEBREW_API_DOMAIN}" | tee -a /etc/environment.d/99-aerocore-mirrors.conf /etc/skel/.config/environment.d/99-aerocore-mirrors.conf >/dev/null
fi

find /etc/environment.d /etc/skel/.config/environment.d -name 99-aerocore-mirrors.conf -type f -exec chmod 0644 {} + 2>/dev/null || true
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  configure_mirrors
fi

/ctx/install-instruments.sh
if [[ "${IMAGE_FLAVOR:-deck}" == deck ]]; then
  /ctx/patch-bazzite-deck-identity.sh
  /ctx/patch-bazzite-os-branch-select.sh
else
  # Keep the desktop session's upstream checks; only migrate branding.
  source /ctx/patch-desktop-branding.sh
  patch_desktop_branding_migration /usr/libexec/bazzite-user-setup
fi
/ctx/patch-bazzite-rollback-helper.sh
