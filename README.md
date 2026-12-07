# Black Shades

<img src="docs/steamdeck.png" alt="Black Shades running on a Steam Deck" width="800">

David Rosen's [2002 uDevGame entry](https://www.wolfire.com/black-shades/): you
are a psychic bodyguard protecting a VIP from assassins. See the
[original Readme](Readme) for how to play and how scoring works.

This is a continuation of the [icculus.org port](https://www.icculus.org/blackshades/),
now using SDL3, OpenAL Soft and OpenGL 2.1. It is tested on macOS (Apple Silicon)
and Steam Deck, and builds from source on Linux.

## Install

Download a prebuilt binary from the
[releases page](https://github.com/dlh/blackshades/releases).

### macOS

1. Unzip `blackshades-<version>-macos.zip` and move `Black Shades.app` to
   Applications or `~/Applications`; opened from Downloads, it may fail to launch.
2. Open it. The app is ad-hoc signed, not notarized, so macOS blocks the first
   launch. To allow it, open System Settings > Privacy & Security, click Open Anyway
   next to the message about Black Shades, then click Open Anyway again when the
   app launches.

### Steam Deck

1. Unpack `blackshades-<version>-steamdeck.tar.gz` somewhere writable on the
   Deck; the game saves its settings and high score there:
   `mkdir -p ~/Games && tar xzf blackshades-*-steamdeck.tar.gz -C ~/Games`
2. In Desktop Mode, choose Steam > Games > Add a Non-Steam Game to My Library and
   add `~/Games/blackshades/blackshades`.
3. To give it an icon, open the game's Properties in Steam, click the blank
   square beside its name and choose `~/Games/blackshades/blackshades.png`.

Launched from Steam on a Deck, the game runs fullscreen. Use a gamepad controller
layout for the controls below; keyboard and mouse layouts also work.

### Linux

There is no prebuilt package for desktop Linux; [build from source](#from-source).

<details>
<summary>Verify a download</summary>

Releases from 1.0.2 on are
[immutable](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases),
signed and attested; earlier releases can't be verified this way.

With the [GitHub CLI](https://cli.github.com), check that the file belongs to
the release and that the release workflow built it:

```sh
VERSION=1.0.2
ARCHIVE=$(ls blackshades-$VERSION-*)
gh release verify-asset v$VERSION $ARCHIVE --repo dlh/blackshades
gh attestation verify $ARCHIVE --repo dlh/blackshades \
    --signer-workflow dlh/blackshades/.github/workflows/release.yml \
    --source-ref refs/tags/v$VERSION
```

Or, with [cosign](https://docs.sigstore.dev/cosign/system_config/installation/),
download `checksums.txt` and `checksums.txt.sigstore.json` next to the file and
check the signed checksums:

```sh
VERSION=1.0.2
cosign verify-blob checksums.txt --bundle checksums.txt.sigstore.json \
    --certificate-identity https://github.com/dlh/blackshades/.github/workflows/release.yml@refs/tags/v$VERSION \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com
sha256sum --check --ignore-missing checksums.txt
```

</details>

## Controls

| Keyboard and mouse | Gamepad | Action |
| --- | --- | --- |
| WASD | Left stick | Walk |
| Shift | L1 or L3 (hold) | Run |
| Mouse | Right stick | Look |
| Left click | R2 | Fire, smash, disarm or pick up, depending on stance |
| Ctrl (hold) | B or R3 (toggle) | Crouch / zoom |
| Q | L2 | Aim / un-aim |
| R | X | Reload |
| E | R1 | Psychic aim |
| Z | Y | Toggle soul release |
| Space | A | Dive (while running forward) |
| Esc | Start | Menu |
| Mouse, left click | D-pad or left stick, A or R2 | Choose a menu item |
| Ctrl+G | | Grab / release the mouse |
| Option+Return or Alt+Return | | Toggle fullscreen |

Gamepad buttons are named by position on an Xbox layout, which matches the Deck.
On a gamepad, walking also stands you up from a crouch.

## Settings

The game creates `config.txt` and a high score file on first run:

- **macOS app:** `config.txt` and `Highscore` in
  `~/Library/Application Support/Black Shades/`.
- **Everywhere else:** `config.txt` next to `Data/`, and `Data/Highscore`.

The game writes `config.txt` only when it's missing, so edits to it stay.

- The screen size sets the initial window size in points; the window is resizable.
- Set "Show fps and other info" to 1 to enable the debug keys listed in the
  [original Readme](Readme).

## Building

### From source

Install the dependencies. On macOS with Homebrew:

```sh
brew install cmake pkgconf sdl3 openal-soft libvorbis
```

On Ubuntu 26.04 or later:

```sh
sudo apt install build-essential cmake pkg-config libsdl3-dev libopenal-dev \
  libvorbis-dev libgl-dev libglu1-mesa-dev
```

On Fedora:

```sh
sudo dnf install gcc-c++ cmake pkgconf-pkg-config SDL3-devel openal-soft-devel \
  libvorbis-devel mesa-libGL-devel mesa-libGLU-devel
```

On Arch Linux:

```sh
sudo pacman -S --needed base-devel cmake sdl3 openal libvorbis glu
```

Other Linux distributions need the same libraries, with SDL 3.4 or later and
CMake 3.25 or later. Debian 13 ships SDL 3.2, which is too old.

Then build and run:

```sh
cmake -S . -B build
cmake --build build -j
./build/blackshades
```

The game finds `Data/` relative to the current directory or the executable, so it
runs from anywhere.

### macOS app

```sh
packaging/macos/build.sh
```

This builds `dist/blackshades-macos.zip`, holding `Black Shades.app` with the
Homebrew libraries bundled inside, so it runs on Macs without Homebrew. The app
needs the macOS version it was built on, or later; the script prints that version.

### Steam Deck archive

Requires Docker; runs on any machine.

```sh
packaging/steamdeck/build.sh
```

This builds `dist/blackshades-steamdeck.tar.gz`.

### Releases

Pushing a tag that starts with `v`, such as `v1.0.2`, publishes an immutable
GitHub release.

## Credits

Black Shades is by David Rosen, with music by John Graham and Carlos Camacho and
weapon models by David Drew. The icculus.org port is by relnev, theoddone33,
icculus and zakk. See [Readme](Readme) and
[IF_THIS_IS_A_README_YOU_HAVE_WON](IF_THIS_IS_A_README_YOU_HAVE_WON) for details.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

GNU General Public License version 3 or later
([source via Wikipedia](https://en.wikipedia.org/wiki/Black_Shades)); see
[COPYING](COPYING). The original 2002 uDevGame license is kept in
[uDevGame_License](uDevGame_License) for reference.
