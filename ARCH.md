# Arch Linux packaging

Build a native Arch package from the same pinned upstream source and four binaries used by the Debian/Ubuntu package.

## Build

Install the build toolchain and runtime libraries, then from the repository root run:

    makepkg -si

The initial PKGBUILD targets x86_64. ARM64 remains a possible follow-up, but needs an Arch ARM dependency/toolchain validation first. It builds upstream tag v0.5.2 by default. To move to another upstream release, update pkgver in PKGBUILD. The Tauri/Tao/Wry lockfile workaround remains scoped to the Desktop app, matching the existing Debian build.

To build without installing, run makepkg -s. The package installs the Desktop app, CLI, Server, Runner, application launcher, icon, and build identity metadata. Executables are webcodex-desktop, webcodex, webcodex-server, and webcodex-runner.

This is a local source build, not an official upstream release. It has not yet been validated on a live Arch Linux system.
