#!/bin/bash
#
# VoiceInk Complete Build Script for macOS (Apple Silicon / M1)
#
# This script builds everything from scratch:
# 1. Clones and builds whisper.cpp XCFramework
# 2. Sets up the framework with correct headers and module map
# 3. Builds VoiceInk
#
# Prerequisites:
# - macOS 14.0+
# - Xcode (with command line tools)
# - nix (with flakes enabled) OR cmake installed via other means
#
# Usage:
#   ./scripts/build-all.sh
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
DEPS_DIR="$HOME/VoiceInk-Dependencies"
WHISPER_DIR="$DEPS_DIR/whisper.cpp"
XCFRAMEWORK_DIR="$WHISPER_DIR/build-apple/whisper.xcframework"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo_step() {
    echo -e "${GREEN}==>${NC} $1"
}

echo_warning() {
    echo -e "${YELLOW}Warning:${NC} $1"
}

echo_error() {
    echo -e "${RED}Error:${NC} $1"
}

# Check prerequisites
check_prerequisites() {
    echo_step "Checking prerequisites..."

    # Check Xcode
    if ! command -v xcodebuild &> /dev/null; then
        echo_error "xcodebuild not found. Please install Xcode."
        exit 1
    fi

    # Check for cmake (either system or via nix)
    if command -v cmake &> /dev/null; then
        echo "  cmake: $(cmake --version | head -1)"
        USE_NIX=false
    elif command -v nix &> /dev/null; then
        echo "  cmake: will use nix flake"
        USE_NIX=true
    else
        echo_error "cmake not found. Install cmake or nix."
        echo "  Option 1: brew install cmake"
        echo "  Option 2: Install nix from https://nixos.org/download.html"
        exit 1
    fi

    echo "  xcodebuild: $(xcodebuild -version | head -1)"
    echo "  Prerequisites OK"
}

# Clone or update whisper.cpp
setup_whisper_repo() {
    echo_step "Setting up whisper.cpp..."

    mkdir -p "$DEPS_DIR"

    if [ ! -d "$WHISPER_DIR" ]; then
        echo "  Cloning whisper.cpp..."
        git clone https://github.com/ggerganov/whisper.cpp.git "$WHISPER_DIR"
    else
        echo "  Updating whisper.cpp..."
        (cd "$WHISPER_DIR" && git pull)
    fi
}

# Build whisper.cpp XCFramework for macOS only
build_whisper_framework() {
    echo_step "Building whisper.cpp XCFramework..."

    cd "$WHISPER_DIR"

    # Configuration
    MACOS_MIN_OS_VERSION=13.3
    BUILD_SHARED_LIBS=OFF
    WHISPER_BUILD_EXAMPLES=OFF
    WHISPER_BUILD_TESTS=OFF
    WHISPER_BUILD_SERVER=OFF
    GGML_METAL=ON
    GGML_METAL_EMBED_LIBRARY=ON
    GGML_BLAS_DEFAULT=ON
    GGML_METAL_USE_BF16=ON
    GGML_OPENMP=OFF

    COMMON_C_FLAGS="-Wno-macro-redefined -Wno-shorten-64-to-32 -Wno-unused-command-line-argument -g"
    COMMON_CXX_FLAGS="-Wno-macro-redefined -Wno-shorten-64-to-32 -Wno-unused-command-line-argument -g"

    # Use Xcode's tools directly
    XCODE_DEV="/Applications/Xcode.app/Contents/Developer"
    MACOS_SDK="${XCODE_DEV}/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    CC="${XCODE_DEV}/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang"
    CXX="${XCODE_DEV}/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang++"

    # Verify tools exist
    if [ ! -f "$CC" ]; then
        echo_error "Xcode clang not found at $CC"
        exit 1
    fi

    if [ ! -d "$MACOS_SDK" ]; then
        echo_error "macOS SDK not found at $MACOS_SDK"
        exit 1
    fi

    # Clean previous builds
    rm -rf build-apple build-macos

    # Determine cmake command
    if [ "$USE_NIX" = true ]; then
        CMAKE_CMD="nix develop $PROJECT_DIR --impure --command cmake"
    else
        CMAKE_CMD="cmake"
    fi

    # Build for macOS (arm64 + x86_64 universal)
    echo "  Configuring cmake..."
    $CMAKE_CMD -B build-macos -G "Unix Makefiles" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_OSX_DEPLOYMENT_TARGET=${MACOS_MIN_OS_VERSION} \
        -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
        -DCMAKE_SYSTEM_NAME=Darwin \
        -DCMAKE_OSX_SYSROOT="$MACOS_SDK" \
        -DCMAKE_C_COMPILER="$CC" \
        -DCMAKE_CXX_COMPILER="$CXX" \
        -DCMAKE_C_FLAGS="${COMMON_C_FLAGS}" \
        -DCMAKE_CXX_FLAGS="${COMMON_CXX_FLAGS}" \
        -DBUILD_SHARED_LIBS=${BUILD_SHARED_LIBS} \
        -DWHISPER_BUILD_EXAMPLES=${WHISPER_BUILD_EXAMPLES} \
        -DWHISPER_BUILD_TESTS=${WHISPER_BUILD_TESTS} \
        -DWHISPER_BUILD_SERVER=${WHISPER_BUILD_SERVER} \
        -DGGML_METAL_EMBED_LIBRARY=${GGML_METAL_EMBED_LIBRARY} \
        -DGGML_BLAS_DEFAULT=${GGML_BLAS_DEFAULT} \
        -DGGML_METAL=${GGML_METAL} \
        -DGGML_METAL_USE_BF16=${GGML_METAL_USE_BF16} \
        -DGGML_NATIVE=OFF \
        -DGGML_OPENMP=${GGML_OPENMP}

    echo "  Building..."
    $CMAKE_CMD --build build-macos --config Release -j$(sysctl -n hw.ncpu)

    echo "  Build complete"
}

# Create framework structure with correct headers
create_framework() {
    echo_step "Creating framework structure..."

    cd "$WHISPER_DIR"

    FRAMEWORK_DIR="build-macos/framework/whisper.framework"

    # Create framework structure
    mkdir -p ${FRAMEWORK_DIR}/Versions/A/Headers
    mkdir -p ${FRAMEWORK_DIR}/Versions/A/Modules
    mkdir -p ${FRAMEWORK_DIR}/Versions/A/Resources

    # Create symbolic links (macOS versioned structure)
    ln -sf A ${FRAMEWORK_DIR}/Versions/Current
    ln -sf Versions/Current/Headers ${FRAMEWORK_DIR}/Headers
    ln -sf Versions/Current/Modules ${FRAMEWORK_DIR}/Modules
    ln -sf Versions/Current/Resources ${FRAMEWORK_DIR}/Resources
    ln -sf Versions/Current/whisper ${FRAMEWORK_DIR}/whisper

    # Copy headers (excluding C++ only headers like ggml-cpp.h)
    echo "  Copying headers..."
    cp include/whisper.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/gguf.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml-alloc.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml-backend.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml-metal.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml-cpu.h ${FRAMEWORK_DIR}/Versions/A/Headers/
    cp ggml/include/ggml-blas.h ${FRAMEWORK_DIR}/Versions/A/Headers/

    # Create module map (NO ggml-cpp.h - it's C++ only)
    echo "  Creating module map..."
    cat > ${FRAMEWORK_DIR}/Versions/A/Modules/module.modulemap << 'EOF'
framework module whisper {
    header "whisper.h"
    header "ggml.h"
    header "gguf.h"
    header "ggml-alloc.h"
    header "ggml-backend.h"
    header "ggml-metal.h"
    header "ggml-cpu.h"
    header "ggml-blas.h"
    export *
}
EOF

    # Create Info.plist
    echo "  Creating Info.plist..."
    cat > ${FRAMEWORK_DIR}/Versions/A/Resources/Info.plist << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>whisper</string>
    <key>CFBundleIdentifier</key>
    <string>ggml.whisper</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>whisper</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>13.3</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
</dict>
</plist>
EOF

    # Combine static libraries
    echo "  Combining static libraries..."
    LIBS_TO_COMBINE=(
        "build-macos/src/libwhisper.a"
        "build-macos/ggml/src/libggml.a"
        "build-macos/ggml/src/libggml-base.a"
        "build-macos/ggml/src/libggml-cpu.a"
        "build-macos/ggml/src/ggml-metal/libggml-metal.a"
        "build-macos/ggml/src/ggml-blas/libggml-blas.a"
    )

    EXISTING_LIBS=()
    for lib in "${LIBS_TO_COMBINE[@]}"; do
        if [ -f "$lib" ]; then
            EXISTING_LIBS+=("$lib")
        fi
    done

    /usr/bin/libtool -static -o ${FRAMEWORK_DIR}/Versions/A/whisper "${EXISTING_LIBS[@]}"

    # Create XCFramework
    echo "  Creating XCFramework..."
    mkdir -p build-apple
    /usr/bin/xcodebuild -create-xcframework \
        -framework $(pwd)/build-macos/framework/whisper.framework \
        -output $(pwd)/build-apple/whisper.xcframework

    echo "  XCFramework created at: $XCFRAMEWORK_DIR"
}

# Setup symlink for Xcode project expected path
setup_symlink() {
    echo_step "Setting up symlink for Xcode project..."

    # The Xcode project expects the framework at ~/Projects/VoiceInk-Dependencies/
    EXPECTED_PATH="$HOME/Projects/VoiceInk-Dependencies"

    mkdir -p "$EXPECTED_PATH"

    if [ -L "$EXPECTED_PATH/whisper.cpp" ]; then
        rm "$EXPECTED_PATH/whisper.cpp"
    fi

    ln -sf "$WHISPER_DIR" "$EXPECTED_PATH/whisper.cpp"
    echo "  Symlink created: $EXPECTED_PATH/whisper.cpp -> $WHISPER_DIR"
}

# Build VoiceInk
build_voiceink() {
    echo_step "Building VoiceInk..."

    cd "$PROJECT_DIR"

    # Clean Xcode derived data for this project
    rm -rf ~/Library/Developer/Xcode/DerivedData/VoiceInk-*

    # Build with ad-hoc signing (for local use)
    xcodebuild -project VoiceInk.xcodeproj \
        -scheme VoiceInk \
        -configuration Debug \
        CODE_SIGN_IDENTITY="-" \
        CODE_SIGNING_REQUIRED=NO \
        CODE_SIGNING_ALLOWED=NO \
        build

    echo "  Build complete"
}

# Find and display app location
show_result() {
    echo ""
    echo_step "Build Complete!"
    echo ""

    APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData -name "VoiceInk.app" -type d 2>/dev/null | head -1)

    if [ -n "$APP_PATH" ]; then
        echo "  App location: $APP_PATH"
        echo ""
        echo "  To run the app:"
        echo "    open \"$APP_PATH\""
        echo ""
        echo "  Or use: make run"
    else
        echo_warning "Could not find VoiceInk.app in DerivedData"
    fi

    echo ""
    echo "  Note: First run may require granting permissions:"
    echo "    - Microphone access"
    echo "    - Accessibility access"
    echo "    - Screen Recording (for text selection features)"
}

# Main
main() {
    echo ""
    echo "=========================================="
    echo "  VoiceInk Build Script for macOS M1"
    echo "=========================================="
    echo ""

    check_prerequisites
    setup_whisper_repo
    build_whisper_framework
    create_framework
    setup_symlink
    build_voiceink
    show_result
}

main "$@"
