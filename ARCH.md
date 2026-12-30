# Arch Linux packaging

Build a native Arch package from the same pinned upstream source and four binaries used by the Debian/Ubuntu package.

## Build

Install the build toolchain and runtime libraries, then from the repository root run:

    makepkg -si

The initial PKGBUILD targets x86_64. ARM64 remains a possible follow-up, but needs an Arch ARM dependency/toolchain validation first. It builds upstream tag v0.5.2 by default. To move to another upstream release, update pkgver in PKGBUILD. The Tauri/Tao/Wry lockfile workaround remains scoped to the Desktop app, matching the existing Debian build. The Arch script also refreshes the build copy's AWS-LC dependency from aws-lc-rs 1.18.0 to 1.18.2 (aws-lc-sys 0.46.0), which contains the upstream Linux linker fix; the pinned source tag itself is unchanged.

To build without installing, run makepkg -s. The package installs the Desktop app, CLI, Server, Runner, application launcher, icon, and build identity metadata. Executables are webcodex-desktop, webcodex, webcodex-server, and webcodex-runner.

This is a local source build, not an official upstream release. It has not yet been validated on a live Arch Linux system.


## GitHub Actions build

The `Arch Linux package` workflow builds the package inside a clean `archlinux:latest` container on a GitHub-hosted Ubuntu runner. The checkout is mounted read-only and copied into the container before building, so the build does not change runner-owned Git files. It runs for relevant pull requests and pushes to `main` or `arch-packaging`, and can also be started manually from the Actions tab.

When the build succeeds, download the `webcodex-desktop-arch-x86_64` artifact from the workflow run. This validates the packaging in the current Arch container image; it does not replace testing the installed application on a real Arch desktop.
