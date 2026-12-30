#!/usr/bin/env bash
set -Eeuo pipefail

# Build native Arch Linux packages from pinned upstream WebCodex source.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/yyjeqhc/webcodex.git}"
UPSTREAM_REF="${UPSTREAM_REF:-v0.5.2}"
ARCH_PKGROOT="${ARCH_PKGROOT:-$ROOT_DIR/dist/arch-root}"
KEEP_WORKDIR="${KEEP_WORKDIR:-0}"

# Tauri 2.12 picks up the upstream Tao Wayland window-decoration fixes.
# Only the Desktop lockfile is updated; the CLI/Server/Runner lockfile stays pristine.
DESKTOP_TAURI_VERSION="${DESKTOP_TAURI_VERSION:-2.12.7}"
DESKTOP_TAURI_BUILD_VERSION="${DESKTOP_TAURI_BUILD_VERSION:-2.7.6}"
DESKTOP_TAO_VERSION="${DESKTOP_TAO_VERSION:-0.37.3}"
DESKTOP_WRY_VERSION="${DESKTOP_WRY_VERSION:-0.57.0}"

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
log() { printf '\n==> %s\n' "$*"; }

case "$(uname -m)" in
  x86_64) HOST_ARCH=x86_64; RUST_TARGET=x86_64-unknown-linux-gnu ;;
  aarch64) HOST_ARCH=aarch64; RUST_TARGET=aarch64-unknown-linux-gnu ;;
  *) fail "Unsupported host architecture: $(uname -m)" ;;
esac

command -v git >/dev/null || fail 'git is required.'
command -v rustup >/dev/null || fail 'rustup is required. Install Rust with https://rustup.rs.'
rustup toolchain install stable --profile minimal >/dev/null
export RUSTUP_TOOLCHAIN=stable
command -v cargo >/dev/null || fail 'Cargo is required.'
command -v rustc >/dev/null || fail 'rustc is required.'
command -v node >/dev/null || fail 'Node.js 22 is required.'
command -v npm >/dev/null || fail 'npm is required.'

NODE_MAJOR="$(node -p 'Number(process.versions.node.split(".")[0])')"
[[ "$NODE_MAJOR" == 22 ]] || fail "Node.js 22 is required; found $(node --version)."

for framework_version in \
  "$DESKTOP_TAURI_VERSION" \
  "$DESKTOP_TAURI_BUILD_VERSION" \
  "$DESKTOP_TAO_VERSION" \
  "$DESKTOP_WRY_VERSION"
do
  [[ "$framework_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid Desktop framework version: $framework_version"
done

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/webcodex-desktop-build.XXXXXX")"
cleanup() {
  if [[ "$KEEP_WORKDIR" == 1 ]]; then
    printf '\nBuild workspace retained at: %s\n' "$WORK_DIR"
  else
    rm -rf -- "$WORK_DIR"
  fi
}
trap cleanup EXIT

SOURCE_DIR="$WORK_DIR/webcodex"
log "Cloning upstream WebCodex ($UPSTREAM_REF)"
git clone --filter=blob:none --no-checkout "$UPSTREAM_URL" "$SOURCE_DIR"
git -C "$SOURCE_DIR" fetch --depth=1 origin "$UPSTREAM_REF"
git -C "$SOURCE_DIR" checkout --detach FETCH_HEAD

SOURCE_SHA="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
BUILT_AT="$(git -C "$SOURCE_DIR" show -s --format=%ct HEAD)"
# Pin the exact shared identity expected by the package verifier. Without
# this override upstream intentionally embeds only a 12-character short SHA.
export WEBCODEX_GIT_COMMIT="$SOURCE_SHA"
export WEBCODEX_GIT_DIRTY=false
export WEBCODEX_BUILT_AT="$BUILT_AT"
VERSION="$(node -e 'const c=require(process.argv[1]); process.stdout.write(c.version)' "$SOURCE_DIR/apps/desktop/src-tauri/tauri.conf.json")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]] || fail "Unexpected Desktop version: $VERSION"
[[ -z "${PKGVER:-}" || "$VERSION" == "$PKGVER" ]] || fail "Upstream Desktop version $VERSION does not match PKGBUILD pkgver $PKGVER."

log "Installing JavaScript dependencies"
npm ci --prefix "$SOURCE_DIR/frontend"
npm ci --prefix "$SOURCE_DIR/apps/desktop"

log "Refreshing the AWS-LC linker fix for the current Linux toolchain"
(
  cd "$SOURCE_DIR"
  # aws-lc-rs 1.18.2 / aws-lc-sys 0.46.0 fixes missing native AWS-LC
  # symbols seen with current Arch linkers; keep this change in the build copy.
  cargo update --package aws-lc-rs --precise 1.18.2
)

# Force conventional symbol names for AWS-LC. This avoids the special
# U+0001-prefixed bindings that can fail to link with non-LLVM Rust backends.
export AWS_LC_SYS_NO_U1_BINDINGS=1

# Arch's Rust toolchain injects LLD as the default linker. In this build,
# LLD fails to extract the AWS-LC static archive members even though the
# symbols are present. Use GNU ld.bfd explicitly for all Cargo link steps.
unset CARGO_ENCODED_RUSTFLAGS
export RUSTFLAGS="${RUSTFLAGS:+$RUSTFLAGS }-C link-arg=-fuse-ld=bfd"

log "Building WebCodex CLI, Server, and Runner"
(
  cd "$SOURCE_DIR"
  rustc --version --verbose
  cargo --version
  cargo build -vv --locked --profile dogfood --target "$RUST_TARGET" \
    -p webcodex -p webcodex-cli -p webcodex-runner
)

TAURI_MANIFEST="$SOURCE_DIR/apps/desktop/src-tauri/Cargo.toml"
TAURI_LOCK="$SOURCE_DIR/apps/desktop/src-tauri/Cargo.lock"

log "Updating only the Desktop framework lockfile for the Linux window-decoration fix"
cargo update --manifest-path "$TAURI_MANIFEST" -p tauri --precise "$DESKTOP_TAURI_VERSION"
cargo update --manifest-path "$TAURI_MANIFEST" -p tauri-build --precise "$DESKTOP_TAURI_BUILD_VERSION"
cargo update --manifest-path "$TAURI_MANIFEST" -p tao --precise "$DESKTOP_TAO_VERSION"
cargo update --manifest-path "$TAURI_MANIFEST" -p wry --precise "$DESKTOP_WRY_VERSION"

python3 - "$TAURI_LOCK" \
  "$DESKTOP_TAURI_VERSION" "$DESKTOP_TAURI_BUILD_VERSION" \
  "$DESKTOP_TAO_VERSION" "$DESKTOP_WRY_VERSION" <<'PY'
import sys
import tomllib
from pathlib import Path

lock_path = Path(sys.argv[1])
expected = dict(zip(
    ("tauri", "tauri-build", "tao", "wry"),
    sys.argv[2:],
    strict=True,
))
with lock_path.open("rb") as stream:
    lock = tomllib.load(stream)
actual = {}
for package in lock.get("package", []):
    name = package.get("name")
    if name in expected:
        actual[name] = package.get("version")
mismatches = {
    name: (actual.get(name), version)
    for name, version in expected.items()
    if actual.get(name) != version
}
if mismatches:
    details = ", ".join(
        f"{name}: locked={found!r}, expected={wanted!r}"
        for name, (found, wanted) in mismatches.items()
    )
    raise SystemExit(f"Desktop framework lockfile verification failed: {details}")
print("Verified Desktop framework lockfile:", ", ".join(
    f"{name}={version}" for name, version in expected.items()
))
PY

log "Building Desktop frontend and Tauri application"
(
  cd "$SOURCE_DIR"
  npm run build --prefix apps/desktop
  # The Desktop-only Cargo.lock refresh is intentional and recorded as dirty.
  export WEBCODEX_GIT_DIRTY=true
  cargo build --locked --profile dogfood --target "$RUST_TARGET" \
    --manifest-path apps/desktop/src-tauri/Cargo.toml \
    --features tauri/custom-protocol
)

RUNTIME_BIN_DIR="$SOURCE_DIR/target/$RUST_TARGET/dogfood"
DESKTOP_BIN="$SOURCE_DIR/apps/desktop/src-tauri/target/$RUST_TARGET/dogfood/webcodex-desktop"

log "Assembling the Arch package root"
python3 "$ROOT_DIR/arch/package-local-arch.py" --source-root "$SOURCE_DIR" --runtime-bin-dir "$RUNTIME_BIN_DIR" --desktop-bin "$DESKTOP_BIN" --version "$VERSION" --source-sha "$SOURCE_SHA" --built-at "$BUILT_AT" --arch "$HOST_ARCH" --desktop-tauri-version "$DESKTOP_TAURI_VERSION" --desktop-tauri-build-version "$DESKTOP_TAURI_BUILD_VERSION" --desktop-tao-version "$DESKTOP_TAO_VERSION" --desktop-wry-version "$DESKTOP_WRY_VERSION" --output-root "$ARCH_PKGROOT"

log 'Build complete'
printf 'Upstream commit: %s\n' "$SOURCE_SHA"
printf 'Package root: %s\n' "$ARCH_PKGROOT"
