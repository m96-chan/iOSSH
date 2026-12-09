#!/bin/bash
# Builds libghostty-vt as an xcframework (iOS device, iOS simulator, macOS) into
# build/vendor/, where the spike package in spike/GhosttyEngine expects it.
#
# libghostty-vt has no tagged release and its C API is documented as unstable, so the
# commit is pinned here rather than tracking a branch.
#
# Uses the exact Zig release required by the pinned Ghostty revision.
set -euo pipefail

# Pinned. Moving this is a deliberate act: the C API is documented as unstable.
GHOSTTY_REF="${GHOSTTY_REF:-0c2a290d3a3e2a599be3a43435d778a5896667ee}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${ROOT}/build/ghostty-src"
OUT="${ROOT}/build/ghostty-out"

ZIG_VERSION=0.16.0
ZIG=zig
if ! command -v zig >/dev/null || [ "$(zig version)" != "${ZIG_VERSION}" ]; then
    # Upstream checksums: https://ziglang.org/download/index.json
    case "$(uname -s):$(uname -m)" in
        Darwin:arm64)
            arch=aarch64
            sha256=b23d70deaa879b5c2d486ed3316f7eaa53e84acf6fc9cc747de152450d401489
            ;;
        Darwin:x86_64)
            arch=x86_64
            sha256=0387557ed1877bc6a2e1802c8391953baddba76081876301c522f52977b52ba7
            ;;
        *)
            echo "Install Zig ${ZIG_VERSION} for this platform." >&2
            exit 1
            ;;
    esac
    release="zig-${arch}-macos-${ZIG_VERSION}"
    install_dir="${ROOT}/build/${release}"
    ZIG="${install_dir}/zig"
    if [ ! -x "${ZIG}" ] || [ "$("${ZIG}" version)" != "${ZIG_VERSION}" ]; then
        mkdir -p "${ROOT}/build"
        (
            tmp="$(mktemp -d "${ROOT}/build/zig-download.XXXXXX")"
            trap 'rm -rf "${tmp}"' EXIT
            curl --fail --silent --show-error --location --retry 3 \
                "https://ziglang.org/download/${ZIG_VERSION}/${release}.tar.xz" \
                --output "${tmp}/zig.tar.xz"
            printf '%s  %s\n' "${sha256}" "${tmp}/zig.tar.xz" | shasum -a 256 -c -
            tar -xJf "${tmp}/zig.tar.xz" -C "${tmp}"
            test "$("${tmp}/${release}/zig" version)" = "${ZIG_VERSION}"
            rm -rf "${install_dir}"
            mv "${tmp}/${release}" "${install_dir}"
        )
    fi
fi

if [ ! -d "${WORK}/.git" ]; then
    git init -q "${WORK}"
    git -C "${WORK}" remote add origin https://github.com/ghostty-org/ghostty.git
fi
# Fetching the commit rather than cloning a branch, so a pinned SHA works the same way a
# branch name does and the checkout stays shallow either way.
git -C "${WORK}" fetch -q --depth 1 origin "${GHOSTTY_REF}"
git -C "${WORK}" checkout -q FETCH_HEAD

cd "${WORK}"
"${ZIG}" build -Demit-lib-vt=true -Doptimize=ReleaseFast --prefix "${OUT}"

mkdir -p "${ROOT}/build/vendor"
rm -rf "${ROOT}/build/vendor/ghostty-vt.xcframework"
cp -R "${OUT}/lib/ghostty-vt.xcframework" "${ROOT}/build/vendor/"
echo "ghostty-vt.xcframework -> ${ROOT}/build/vendor/ghostty-vt.xcframework"
