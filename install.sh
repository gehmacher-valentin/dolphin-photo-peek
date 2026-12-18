#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Per-user installer for Dolphin Photo Peek – no root needed, everything goes to ~/.local.
#
#   ./install.sh                  install (asks whether to set up the Space shortcut)
#   ./install.sh --update         git pull + reinstall (also rebuilds the DNG thumbnailer)
#   ./install.sh --uninstall      remove everything again
#
# Options: --no-thumbnailer   skip the fast DNG thumbnail plugin
#          --setup            set up Space shortcut + window icon without asking
#          --no-setup         do not touch Dolphin's shortcuts
#          --enter-rename     additionally make Enter rename files in Dolphin (like macOS)
set -euo pipefail

NAME=dolphin-photo-peek
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/.local/bin"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
PLUGINDIR="$HOME/.local/lib/qt6/plugins/kf6/thumbcreator"
ENVFILE="${XDG_CONFIG_HOME:-$HOME/.config}/environment.d/60-$NAME.conf"

thumbnailer=1 setup=ask enter_rename=0 action=install
for arg in "$@"; do
    case "$arg" in
        --uninstall)       action=uninstall ;;
        --update)          action=update ;;
        --no-thumbnailer)  thumbnailer=0 ;;
        --setup)           setup=yes ;;
        --no-setup)        setup=no ;;
        --enter-rename)    enter_rename=1 ;;
        -h|--help)         sed -n '4,15p' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }

refresh_kde() { command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true; }

if [[ $action == update ]]; then
    [[ -d "$HERE/.git" ]] || { echo "--update needs a git clone (git clone https://github.com/gehmacher-valentin/$NAME)"; exit 1; }
    say "Fetching the latest version …"
    git -C "$HERE" pull --ff-only
    args=()
    for arg in "$@"; do [[ $arg != --update ]] && args+=("$arg"); done
    [[ $setup == ask ]] && args+=(--no-setup)        # keep existing shortcuts as they are
    PHOTO_PEEK_UPDATING=1 exec "$HERE/install.sh" "${args[@]}"
fi

if [[ $action == uninstall ]]; then
    say "Removing $NAME …"
    [[ -x "$BIN/$NAME-setup" ]] && "$BIN/$NAME-setup" --remove || true
    rm -f "$BIN/$NAME" "$BIN/$NAME-setup" \
          "$DATA/kio/servicemenus/$NAME.desktop" "$DATA/applications/$NAME-viewer.desktop" \
          "$PLUGINDIR/dngpreview.so" "$ENVFILE" "${XDG_CONFIG_HOME:-$HOME/.config}/$NAME.conf"
    rm -rf "$DATA/$NAME"
    refresh_kde
    say "Done. Restart Dolphin (and log out/in if the DNG thumbnailer was installed)."
    exit 0
fi

# ── dependencies ──────────────────────────────────────────────────────────────
missing=()
command -v python3  >/dev/null || missing+=("python3")
command -v exiftool >/dev/null || missing+=("exiftool")
command -v magick   >/dev/null || missing+=("ImageMagick 7 (magick)")
qml_ok=0
for p in /usr/lib/qt6/bin/qml /usr/lib64/qt6/bin/qml /usr/lib/x86_64-linux-gnu/qt6/bin/qml \
         /usr/lib/aarch64-linux-gnu/qt6/bin/qml "$(command -v qml6 || true)" "$(command -v qml-qt6 || true)"; do
    [[ -n $p && -x $p ]] && qml_ok=1 && break
done
(( qml_ok )) || missing+=("Qt 6 qml runtime")
if ! compgen -G "/usr/lib*/qt6/qml/org/kde/kirigami" >/dev/null && ! compgen -G "/usr/lib/*/qt6/qml/org/kde/kirigami" >/dev/null; then
    missing+=("Kirigami (KF6)")
fi
if (( ${#missing[@]} )); then
    warn "Missing: ${missing[*]}"
    echo "  Arch:          sudo pacman -S --needed python perl-image-exiftool imagemagick qt6-declarative kirigami"
    echo "  Fedora:        sudo dnf install python3 perl-Image-ExifTool ImageMagick qt6-qtdeclarative kf6-kirigami"
    echo "  Debian/Ubuntu: sudo apt install python3 libimage-exiftool-perl imagemagick qml6-module-qtquick qml-module-org-kde-kirigami"
    exit 1
fi

# ── Photo Peek itself ─────────────────────────────────────────────────────────
updating=${PHOTO_PEEK_UPDATING:-0}
[[ -x "$BIN/$NAME" ]] && updating=1                  # already installed → behave like an update
say "Installing Photo Peek to ~/.local …"
install -Dm755 "$HERE/src/$NAME"            "$BIN/$NAME"
install -Dm755 "$HERE/src/$NAME-setup"      "$BIN/$NAME-setup"
install -Dm644 "$HERE/src/qml/main.qml"     "$DATA/$NAME/qml/main.qml"
install -Dm644 "$HERE/src/qml/MapView.qml"  "$DATA/$NAME/qml/MapView.qml"
mkdir -p "$DATA/kio/servicemenus" "$DATA/applications"
sed "s|@BINDIR@|$BIN|" "$HERE/data/$NAME.desktop"        > "$DATA/kio/servicemenus/$NAME.desktop"
chmod 755 "$DATA/kio/servicemenus/$NAME.desktop"       # KIO only runs executable service menus from ~
sed "s|@BINDIR@|$BIN|" "$HERE/data/$NAME-viewer.desktop" > "$DATA/applications/$NAME-viewer.desktop"
refresh_kde

# ── optional: fast DNG thumbnails ─────────────────────────────────────────────
if (( thumbnailer )); then
    if command -v make >/dev/null && command -v c++ >/dev/null && [[ -d /usr/include/KF6/KIOGui ]] \
       && pkg-config --exists Qt6Gui libraw_r 2>/dev/null; then
        say "Building the DNG thumbnailer …"
        make -s -C "$HERE/thumbnailer" clean all
        make -s -C "$HERE/thumbnailer" install PLUGINDIR="$PLUGINDIR"
        if [[ ! -f $ENVFILE ]]; then
            mkdir -p "$(dirname "$ENVFILE")"
            printf '# Photo Peek: per-user Qt plugins (fast DNG thumbnails)\nQT_PLUGIN_PATH=${HOME}/.local/lib/qt6/plugins\n' > "$ENVFILE"
            warn "DNG thumbnailer installed – log out and back in once so Dolphin picks it up."
            warn "After big KDE/Qt updates run ./install.sh --update (or ./install.sh) again to rebuild it."
        fi
    else
        warn "Skipping the DNG thumbnailer (needs a C++ compiler, make, KIO/KF6 headers, Qt 6 and LibRaw dev files)."
        echo "  Arch:          sudo pacman -S --needed base-devel kio libraw"
        echo "  Fedora:        sudo dnf install gcc-c++ make kf6-kio-devel LibRaw-devel qt6-qtbase-devel"
        echo "  Debian/Ubuntu: sudo apt install build-essential libkf6kio-dev libraw-dev qt6-base-dev"
    fi
fi

# ── optional: Space shortcut in Dolphin + window icon ─────────────────────────
if [[ $setup == ask && $updating == 1 ]]; then
    setup=no                                          # update: leave the existing shortcuts alone
elif [[ $setup == ask ]]; then
    read -r -p "Open Photo Peek with the Space key in Dolphin (like Quick Look)? [Y/n] " answer || answer=n
    [[ ${answer:-y} =~ ^[YyJj] ]] && setup=yes || setup=no
fi
if [[ $setup == yes ]]; then
    if (( enter_rename )); then "$BIN/$NAME-setup" --enter-rename; else "$BIN/$NAME-setup"; fi
fi

version=$("$BIN/$NAME" --version 2>/dev/null | awk '{print $2}')
if [[ $updating == 1 && $setup != yes ]]; then
    say "Updated to Photo Peek $version."
else
    say "Done! Right-click a photo in Dolphin → “Peek (photo info)”$([[ $setup == yes ]] && echo ", or select it and press Space") (restart Dolphin first)."
fi
