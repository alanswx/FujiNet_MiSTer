#!/bin/bash
# FujiNet_MiSTer - cross-build static Expat and Mbed TLS for the native build.
#
#   ./scripts/build-deps.sh
#
# Installs them into deps/expat-install-arm and deps/mbedtls-install-arm, the
# layout ../build.sh looks for. The versions and options are the ones
# docker/Dockerfile uses, so a native build links the same libraries.
#
# Needs: an ARM cross-compiler (ARM_PREFIX, found as in build.sh), cmake, make,
# wget, python3.
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "${SCRIPT_DIR}")"
DEPS_DIR="${DEPS_DIR:-${ROOT_DIR}/deps}"
EXPAT_VER="${EXPAT_VER:-2.10.0}"
MBEDTLS_VER="${MBEDTLS_VER:-3.6.7}"

if [ -z "${ARM_PREFIX}" ]; then
    if [ -f "/opt/gcc-arm-10.2-2020.11-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-gcc" ]; then
        ARM_PREFIX="/opt/gcc-arm-10.2-2020.11-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-"
    elif which arm-linux-gnueabihf-gcc >/dev/null 2>&1; then
        ARM_PREFIX="arm-linux-gnueabihf-"
    else
        echo "Error: no ARM cross-compiler found. Set ARM_PREFIX (see build.sh)."
        exit 1
    fi
fi
echo "Using Cross Compiler: ${ARM_PREFIX}gcc"

JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
SRC_DIR="${DEPS_DIR}/src"
mkdir -p "${SRC_DIR}"
cd "${SRC_DIR}"

# Expat
if [ ! -f "${DEPS_DIR}/expat-install-arm/lib/libexpat.a" ]; then
    [ -f "expat-${EXPAT_VER}.tar.gz" ] || wget -q \
        "https://github.com/libexpat/libexpat/releases/download/R_$(echo "${EXPAT_VER}" | tr . _)/expat-${EXPAT_VER}.tar.gz"
    rm -rf "expat-${EXPAT_VER}" && tar -xzf "expat-${EXPAT_VER}.tar.gz"
    cmake -S "expat-${EXPAT_VER}" -B "expat-${EXPAT_VER}/build" \
        -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=arm \
        -DCMAKE_C_COMPILER="${ARM_PREFIX}gcc" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${DEPS_DIR}/expat-install-arm" -DCMAKE_INSTALL_LIBDIR=lib \
        -DEXPAT_SHARED_LIBS=OFF -DEXPAT_BUILD_DOCS=OFF -DEXPAT_BUILD_EXAMPLES=OFF \
        -DEXPAT_BUILD_TESTS=OFF -DEXPAT_BUILD_TOOLS=OFF
    cmake --build "expat-${EXPAT_VER}/build" -j"${JOBS}"
    cmake --install "expat-${EXPAT_VER}/build"
fi

# Mbed TLS. The release tarball, not the GitHub tag archive: the archive lacks
# the framework submodule and the generated files.
if [ ! -f "${DEPS_DIR}/mbedtls-install-arm/lib/libmbedtls.a" ]; then
    [ -f "mbedtls-${MBEDTLS_VER}.tar.bz2" ] || wget -q \
        "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-${MBEDTLS_VER}/mbedtls-${MBEDTLS_VER}.tar.bz2"
    rm -rf "mbedtls-${MBEDTLS_VER}" && tar -xjf "mbedtls-${MBEDTLS_VER}.tar.bz2"
    # Threading on: the bundled libssh initialises Mbed TLS for pthreads and
    # fails (stderr "Error in auto_init()", no SSH/SFTP) when it is built without.
    (cd "mbedtls-${MBEDTLS_VER}" && \
        python3 scripts/config.py set MBEDTLS_THREADING_C && \
        python3 scripts/config.py set MBEDTLS_THREADING_PTHREAD)
    cmake -S "mbedtls-${MBEDTLS_VER}" -B "mbedtls-${MBEDTLS_VER}/build" \
        -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=arm \
        -DCMAKE_C_COMPILER="${ARM_PREFIX}gcc" -DCMAKE_CXX_COMPILER="${ARM_PREFIX}g++" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${DEPS_DIR}/mbedtls-install-arm" -DCMAKE_INSTALL_LIBDIR=lib \
        -DENABLE_TESTING=OFF -DENABLE_PROGRAMS=OFF -DGEN_FILES=OFF \
        -DMBEDTLS_FATAL_WARNINGS=OFF
    cmake --build "mbedtls-${MBEDTLS_VER}/build" -j"${JOBS}"
    cmake --install "mbedtls-${MBEDTLS_VER}/build"
fi

echo "Done: ${DEPS_DIR}/expat-install-arm, ${DEPS_DIR}/mbedtls-install-arm"
