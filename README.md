# WebCodex Desktop for Linux

Independent Linux `.deb` packages for [WebCodex](https://github.com/yyjeqhc/webcodex), built from the upstream source.

Each package includes WebCodex Desktop and the matching CLI, Server, and Runner binaries. This repository maintains the Linux packaging; it is not an official upstream WebCodex release.

## Supported systems

CI-verified distributions:

- **Ubuntu 24.04 LTS**
- **Debian 13 (Trixie)**

Supported architectures:

- **x86_64** (`amd64`)
- **ARM64** (`arm64`)

## Download and install

Download the `.deb` package for your architecture from [GitHub Releases](https://github.com/kylusm/webcodex-desktop/releases).

Verify the checksum, then install the package:

```bash
sha256sum -c webcodex-desktop-<version>-linux-<arch>.deb.sha256
sudo apt install ./webcodex-desktop-<version>-linux-<arch>.deb
```

Launch **WebCodex Desktop** from your application menu, or run:

```bash
webcodex-desktop
```

To upgrade, install the newer `.deb` package with the same `apt install` command.

To uninstall:

```bash
sudo apt remove webcodex-desktop-dogfood
```

Uninstalling the package does not delete user data in your home directory.

## Build from source

Build on **Ubuntu 24.04** using the same architecture as the package you want to produce. Requirements:

- Node.js 22 and npm
- Stable Rust toolchain
- `build-essential`, `pkg-config`, `libssl-dev`, `libgtk-3-dev`
- `libwebkit2gtk-4.1-dev`, `libayatana-appindicator3-dev`
- `librsvg2-dev`, `libxdo-dev`, `patchelf`, `dpkg-dev`
- Git, curl, and Python 3

Then run:

```bash
git clone https://github.com/kylusm/webcodex-desktop.git
cd webcodex-desktop
bash ./scripts/build-deb.sh
```

The build uses upstream tag `v0.5.2` by default. To build from another upstream branch, tag, or ref:

```bash
UPSTREAM_REF=<ref> bash ./scripts/build-deb.sh
```

Packages and their checksum/build metadata files are written to `dist/`.

## Notes

- The package contains the Desktop app and its matching CLI, Server, and Runner, but does not install or manage system services.
- It does not migrate an existing WebCodex Environment. Back up existing data before replacing another installation with this package.
- For WebCodex features, usage, and application documentation, see the [upstream repository](https://github.com/yyjeqhc/webcodex).
