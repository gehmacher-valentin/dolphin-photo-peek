# Dolphin Photo Peek

**Quick Look for KDE Dolphin, made for photographers.** Select a photo, press <kbd>Space</kbd>,
and a fast viewer opens with the image, a histogram and the capture data (camera, lens, ISO,
aperture, shutter, focal length, location on a map). Use <kbd>←</kbd> <kbd>→</kbd> to browse the whole
folder and the mouse wheel to zoom in. RAW files are fully supported.

It also ships an optional **fast DNG thumbnailer**: Dolphin normally decodes every DNG completely
just to draw a thumbnail, which makes folders of raw files crawl (especially on network
drives). The plugin uses the preview that is embedded in the file instead, which is about 300×
faster.

![Photo Peek showing a photo with its EXIF data](docs/screenshots/main.png)

## Features

- **Space to peek, Space or Esc to close**, like Quick Look on macOS.
- **Browse the folder** with <kbd>←</kbd> <kbd>→</kbd>. You don't need to select anything first. Only the current
  image and its neighbours are prepared, so folders with thousands of photos open instantly.
- **Zoom** with the mouse wheel towards the cursor, drag to pan, double-click to toggle, <kbd>0</kbd> to fit.
  For RAW files the embedded preview is shown first, and the full-resolution image is developed
  in the background only when you actually zoom.
- **Capture data at a glance:** camera, lens, ISO, aperture, shutter, focal length (with 35 mm
  equivalent), exposure compensation, metering, focus, white balance, picture style, shutter count.
- **Map** for photos with GPS data, with reverse-geocoded place name, coordinates and altitude.
- **All metadata:** every tag exiftool knows, grouped and searchable (<kbd>Ctrl</kbd>+<kbd>F</kbd> or <kbd>I</kbd>).
- **Histogram** with clipped shadows and highlights shown as percentages.
- **Copy** a short summary (camera, lens, date, exposure) to the clipboard with <kbd>Ctrl</kbd>+<kbd>C</kbd>.
- **Works on network drives** (SMB/NFS), where Dolphin itself hides metadata.
- **Smooth:** cross-fades between photos and remembers the window size.
- **English and German**, following your system language.

| Map for GPS-tagged photos | Zoom with full-resolution RAW |
|---|---|
| ![Map](docs/screenshots/map.png) | ![Zoom](docs/screenshots/zoom.png) |

| All metadata, searchable | German interface |
|---|---|
| ![All metadata](docs/screenshots/metadata.png) | ![German](docs/screenshots/main-de.png) |

## Installation

### Arch Linux / CachyOS / Manjaro

A `PKGBUILD` is included:

```bash
git clone https://github.com/gehmacher-valentin/dolphin-photo-peek
cd dolphin-photo-peek/packaging/arch
makepkg -si
dolphin-photo-peek-setup     # once per user: Space shortcut + window icon, then restart Dolphin
```

### Any distribution (per user, no root)

```bash
git clone https://github.com/gehmacher-valentin/dolphin-photo-peek
cd dolphin-photo-peek
./install.sh
```

The installer copies everything to `~/.local` and checks the dependencies. If the build tools are
present it also builds the DNG thumbnailer, and it asks whether <kbd>Space</kbd> should open
Photo Peek. Restart Dolphin afterwards. If you installed the DNG thumbnailer, log out and back
in once.

Installer options:

| Option | Effect |
|---|---|
| `--setup` / `--no-setup` | set up the Space shortcut without asking / leave Dolphin's shortcuts alone |
| `--enter-rename` | additionally make <kbd>Enter</kbd> rename files, like on macOS (<kbd>F2</kbd> keeps working, files and folders then open by double-click) |
| `--no-thumbnailer` | skip the DNG thumbnail plugin |
| `--update` | `git pull` and reinstall, which also rebuilds the thumbnailer |
| `--uninstall` | remove everything again, including the shortcuts |

### Dependencies

| | Arch | Fedora | Debian / Ubuntu |
|---|---|---|---|
| Photo Peek | `python perl-image-exiftool imagemagick qt6-declarative kirigami` | `python3 perl-Image-ExifTool ImageMagick qt6-qtdeclarative kf6-kirigami` | `python3 libimage-exiftool-perl imagemagick qml6-module-qtquick qml-module-org-kde-kirigami` |
| Map (optional) | `qt6-location qt6-positioning maplibre-native-qt` | `qt6-qtlocation qt6-qtpositioning` + MapLibre Qt plugin | `qml6-module-qtlocation qml6-module-qtpositioning` + MapLibre Qt plugin |
| DNG thumbnailer (optional) | `base-devel kio libraw` | `gcc-c++ make kf6-kio-devel LibRaw-devel qt6-qtbase-devel` | `build-essential libkf6kio-dev libraw-dev qt6-base-dev` |

You need **ImageMagick 7** (the `magick` command) and the **Qt 6** QML runtime. If the map
modules are missing, the map is simply left out.

The Space shortcut needs a Dolphin version that supports shortcuts for context-menu actions
(KIO 6.24 or newer). With older versions, use the right-click menu
**Peek (photo info)** instead.

## Usage

| Key | Action |
|---|---|
| <kbd>Space</kbd> (in Dolphin) | open the selected photo |
| <kbd>←</kbd> <kbd>→</kbd> | previous / next photo in the folder |
| Mouse wheel, drag, double-click | zoom, pan, toggle zoom |
| <kbd>0</kbd> | fit to window |
| <kbd>Ctrl</kbd>+<kbd>F</kbd> / <kbd>I</kbd> | all metadata with search |
| <kbd>Ctrl</kbd>+<kbd>C</kbd> | copy capture summary |
| <kbd>Space</kbd> / <kbd>Esc</kbd> | close |

From a terminal, `dolphin-photo-peek photo.jpg` browses the photo's folder.
`dolphin-photo-peek a.jpg b.jpg` shows only the given files. `--all` opens the metadata list
directly.

Set `PHOTO_PEEK_LANG=de` or `PHOTO_PEEK_LANG=en` to override the language.

## The DNG thumbnailer

KDE's generic image thumbnailer handles `image/x-adobe-dng` itself and develops the *whole*
raw file for every thumbnail. That takes about 1 s of CPU and reads the entire 15–50 MB
file. Opening a folder with a few hundred DNGs starts several worker processes at 100 % CPU,
and over a network share the desktop can start to stutter.

`dngpreview.so` registers for DNG files and reads the embedded JPEG preview with LibRaw. That
takes about 3 ms, and the preview is rotated according to the EXIF orientation. Files without a
usable preview fall back to normal decoding. Thumbnails that were already generated stay in
`~/.cache/thumbnails`.

The plugin links against KIO. **After major KDE Frameworks or Qt updates, rebuild it**: with a
package, rebuild the package; with the installer, run `./install.sh --update`. If it stops loading,
Dolphin silently falls back to its default thumbnailer: slower, but nothing breaks.

## Updates

- **Package (Arch):** pull the repository and run `makepkg -si` again. If the package gets into the
  AUR, your AUR helper does this for you.
- **Installer:** `./install.sh --update` pulls the latest version and reinstalls it. Your shortcuts
  stay as they are.

Releases are tagged `vX.Y.Z` and listed under
[Releases](https://github.com/gehmacher-valentin/dolphin-photo-peek/releases).

## Privacy

Photo Peek works locally and does not track anything. Two optional network requests happen
**only when you open a photo that contains GPS coordinates** and the map modules are installed:

- Map tiles are loaded from [OpenFreeMap](https://openfreemap.org/).
- The place name is looked up with [Nominatim](https://nominatim.org/) (OpenStreetMap). This
  sends the photo's coordinates.

## How it works

`dolphin-photo-peek` is a small Python script. It reads the metadata with a persistent
`exiftool -stay_open` process and extracts the embedded preview of RAW files. It renders previews
and the histogram with ImageMagick and starts a Qt Quick (QML) window that uses Kirigami icons.
The script and the window communicate through JSON files in a temporary folder. The window
reports which photo it shows, and the script prepares that photo and its neighbours.

```
src/dolphin-photo-peek          viewer backend (Python, stdlib only)
src/dolphin-photo-peek-setup    per-user setup: Dolphin shortcut + KWin window-icon rule
src/qml/                        user interface (Qt 6 / QML)
data/                           Dolphin service menu + hidden .desktop entry for the window icon
thumbnailer/                    fast DNG thumbnailer (C++, KIO plugin, builds with make)
packaging/arch/                 PKGBUILD
```

## Credits

The sample photos in the screenshots are released into the public domain (CC0) on
Wikimedia Commons:
[Superstition Mountains](https://commons.wikimedia.org/wiki/File:Superstition_Mountains_in_Apache_Junction.jpg)
by Eden Aviv,
[Price Building at night](https://commons.wikimedia.org/wiki/File:Price_Building_illuminated_at_night_in_Quebec_City.jpg)
and [black squirrel](https://commons.wikimedia.org/wiki/File:Sciurus_carolinensis_(black_morph)_on_a_rock,_Jardin_universitaire_Roger-Van_den_Hende,_Quebec_City.jpg)
by Wilfredo Rodríguez,
[Bermejales dam tower](https://commons.wikimedia.org/wiki/File:Watch_tower_of_the_dam,_Embalse_de_los_Bermejales,_Andalusia,_Spain.jpg)
by Jebulon.

Map data © OpenStreetMap contributors, tiles by OpenFreeMap / OpenMapTiles.

## License

[GPL-3.0-or-later](LICENSE)
