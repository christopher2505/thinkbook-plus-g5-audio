# Maintainer: Chris
pkgname=thinkbook-plus-g5-audio-dkms
pkgver=1.1.0
pkgrel=2
pkgdesc="Linux audio fix and WMI platform driver (base TAS2781 quirk + docked Android tablet WMI controls) for Lenovo ThinkBook Plus Gen 5 Hybrid (21N9)"
arch=('x86_64')
url="https://github.com/christopher2505/thinkbook-plus-g5-audio.git"
license=('GPL-2.0-only')
depends=('dkms' 'python')
optdepends=(
    'linux-headers: build module for stock Arch kernel'
    'linux-cachyos-headers: build module for CachyOS kernel'
    'linux-lts-headers: build module for Arch LTS kernel'
)
source=(
    'thinkbook_hybrid_wmi.c'
    'Makefile'
    'dkms.conf'
    'thinkbook-tas2781.conf'
    'thinkbook-hybrid-wmi.conf'
    'thinkbook-hybrid'
    'LICENSE'
)
sha256sums=(
    'SKIP'
    'SKIP'
    'SKIP'
    'SKIP'
    'SKIP'
    'SKIP'
    'SKIP'
)

package() {
    local dkms_dir="${pkgdir}/usr/src/thinkbook-hybrid-wmi-${pkgver}"

    install -dm755 "${dkms_dir}"
    install -Dm644 "${srcdir}/thinkbook_hybrid_wmi.c" "${dkms_dir}/thinkbook_hybrid_wmi.c"
    install -Dm644 "${srcdir}/Makefile"               "${dkms_dir}/Makefile"
    install -Dm644 "${srcdir}/dkms.conf"              "${dkms_dir}/dkms.conf"

    # Base speaker TXNW2781 quirk + WMI module autoload
    install -Dm644 "${srcdir}/thinkbook-tas2781.conf" \
        "${pkgdir}/usr/lib/modprobe.d/thinkbook-tas2781.conf"
    install -Dm644 "${srcdir}/thinkbook-hybrid-wmi.conf" \
        "${pkgdir}/usr/lib/modules-load.d/thinkbook-hybrid-wmi.conf"

    # Interactive CLI helper
    install -Dm755 "${srcdir}/thinkbook-hybrid" \
        "${pkgdir}/usr/bin/thinkbook-hybrid"

    install -Dm644 "${srcdir}/LICENSE" \
        "${pkgdir}/usr/share/licenses/${pkgname}/LICENSE"
}
