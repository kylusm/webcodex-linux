#!/usr/bin/env python3
"""Stage verified WebCodex binaries into an Arch package filesystem."""
from __future__ import annotations
import argparse, hashlib, json, os, platform, re, shutil, subprocess, sys
from pathlib import Path

BINARIES = ("webcodex", "webcodex-server", "webcodex-runner")
ARCHES = {"x86_64": "x86_64-unknown-linux-gnu", "aarch64": "aarch64-unknown-linux-gnu"}
VERSION_RE = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$")
SOURCE_RE = re.compile(r"^[0-9a-f]{40}$")

class PackageError(RuntimeError):
    pass

def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def inspect_binary(path):
    try:
        p = subprocess.run([str(path), "--build-info-json"], stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=15,
            env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8"})
    except (OSError, subprocess.SubprocessError) as exc:
        raise PackageError(f"Could not inspect {path.name}") from exc
    if p.returncode:
        raise PackageError(f"{path.name} --build-info-json failed: {p.stderr[-500:]}")
    try:
        data = json.loads(p.stdout)
    except json.JSONDecodeError as exc:
        raise PackageError(f"{path.name} returned invalid build-info JSON") from exc
    if not isinstance(data, dict):
        raise PackageError(f"{path.name} build-info must be an object")
    return data

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("source-root", "runtime-bin-dir", "desktop-bin", "output-root"):
        parser.add_argument("--" + name, type=Path, required=True)
    for name in ("version", "source-sha", "built-at", "desktop-tauri-version",
                 "desktop-tauri-build-version", "desktop-tao-version", "desktop-wry-version"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--arch", choices=tuple(ARCHES), required=True)
    args = parser.parse_args()
    try:
        if not VERSION_RE.fullmatch(args.version) or not SOURCE_RE.fullmatch(args.source_sha):
            raise PackageError("Invalid version or full upstream commit SHA")
        if platform.machine() != args.arch:
            raise PackageError(f"Native architecture mismatch: expected {args.arch}, got {platform.machine()}")
        source = args.source_root.resolve(strict=True)
        runtime = args.runtime_bin_dir.resolve(strict=True)
        binaries = {name: runtime / name for name in BINARIES}
        binaries["webcodex-desktop"] = args.desktop_bin.resolve(strict=True)
        identities = {}
        for name, path in binaries.items():
            if path.is_symlink() or not path.is_file() or not os.access(path, os.X_OK) or not path.stat().st_size:
                raise PackageError(f"{name} must be a non-empty executable regular file")
            info = inspect_binary(path)
            expected = {"binary": name, "version": args.version, "git_commit": args.source_sha,
                        "git_dirty": name == "webcodex-desktop", "target": ARCHES[args.arch],
                        "architecture": args.arch}
            mismatches = [key for key, value in expected.items() if info.get(key) != value]
            if mismatches or info.get("environment_data_format") != 1 or str(info.get("built_at")) != args.built_at:
                raise PackageError(f"{name} build identity mismatch: {', '.join(mismatches) or 'format/built_at'}")
            identities[name] = info

        icon = source / "apps/desktop/src-tauri/icons/128x128.png"
        if not icon.is_file():
            raise PackageError(f"Desktop icon missing: {icon}")
        root = args.output_root.resolve()
        if root.exists():
            shutil.rmtree(root)
        libdir = root / "usr/lib/webcodex-desktop"
        runtime_dir = libdir / "webcodex-runtime"
        runtime_dir.mkdir(parents=True)
        shutil.copy2(binaries["webcodex-desktop"], libdir / "webcodex-desktop")
        for name in BINARIES:
            shutil.copy2(binaries[name], runtime_dir / name)
        for path in [libdir / "webcodex-desktop", *(runtime_dir / name for name in BINARIES)]:
            path.chmod(0o755)

        bindir = root / "usr/bin"
        bindir.mkdir(parents=True)
        os.symlink("../lib/webcodex-desktop/webcodex-desktop", bindir / "webcodex-desktop")
        for name in BINARIES:
            os.symlink(f"../lib/webcodex-desktop/webcodex-runtime/{name}", bindir / name)

        icon_dest = root / "usr/share/icons/hicolor/128x128/apps/webcodex-desktop.png"
        icon_dest.parent.mkdir(parents=True)
        shutil.copy2(icon, icon_dest)
        desktop = root / "usr/share/applications/webcodex-desktop.desktop"
        desktop.parent.mkdir(parents=True)
        desktop.write_text("[Desktop Entry]\nType=Application\nName=WebCodex Desktop\n"
            "Comment=WebCodex native desktop application\nExec=webcodex-desktop\n"
            "Icon=webcodex-desktop\nTerminal=false\nCategories=Development;Utility;\n"
            "StartupWMClass=webcodex-desktop\n", encoding="utf-8")

        metadata = {"version": args.version, "source_sha": args.source_sha,
            "source_built_at": args.built_at, "architecture": args.arch,
            "target": ARCHES[args.arch], "build_info": identities,
            "desktop_framework": {"tauri": args.desktop_tauri_version,
                "tauri_build": args.desktop_tauri_build_version, "tao": args.desktop_tao_version,
                "wry": args.desktop_wry_version},
            "sha256": {name: digest(path) for name, path in binaries.items()}}
        meta = root / "usr/share/webcodex-desktop/build-info.json"
        meta.parent.mkdir(parents=True)
        meta.write_text(json.dumps(metadata, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(json.dumps({"output_root": str(root), "source_sha": args.source_sha, "architecture": args.arch}))
        return 0
    except (PackageError, OSError, ValueError) as exc:
        print(f"Arch package staging failed: {exc}", file=sys.stderr)
        return 1

if __name__ == "__main__":
    raise SystemExit(main())
