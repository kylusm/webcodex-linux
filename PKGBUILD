# Maintainer: WebCodex Linux packagers
pkgname=webcodex-desktop
pkgver=0.5.2
pkgrel=1
pkgdesc='WebCodex native desktop application and matching CLI, Server, and Runner'
arch=('x86_64' 'aarch64')
url='https://github.com/yyjeqhc/webcodex'
license=('Apache-2.0')
depends=('webkit2gtk-4.1' 'gtk3' 'libayatana-appindicator' 'librsvg' 'xdotool')
makedepends=('base-devel' 'git' 'rustup' 'nodejs-lts-jod' 'npm' 'python' 'openssl' 'pkgconf' 'patchelf')
options=(!strip)

build() {
  cd "$startdir"
  export UPSTREAM_REF="v${pkgver}"
  export PKGVER="${pkgver}"
  export ARCH_PKGROOT="$srcdir/package-root"
  bash ./arch/build-arch.sh
}

package() {
  install -d "$pkgdir"
  cp -a "$srcdir/package-root/." "$pkgdir/"
}
