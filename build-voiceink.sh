#!/bin/bash
#
# Build VoiceInk for macOS
# Run this script from a regular terminal (not from Claude Code)
#

set -e

echo "=== VoiceInk Build Script ==="
echo ""

# Check whisper.xcframework exists
WHISPER_FRAMEWORK="$HOME/VoiceInk-Dependencies/whisper.cpp/build-apple/whisper.xcframework"
if [ ! -d "$WHISPER_FRAMEWORK" ]; then
    echo "Error: whisper.xcframework not found at $WHISPER_FRAMEWORK"
    echo "Please run the whisper build first."
    exit 1
fi

echo "✓ whisper.xcframework found"

# Build VoiceInk
echo ""
echo "Building VoiceInk..."
xcodebuild -project VoiceInk.xcodeproj \
    -scheme VoiceInk \
    -configuration Debug \
    CODE_SIGN_IDENTITY="" \
    build

echo ""
echo "=== Build Complete ==="
echo ""
echo "To run the app:"
echo "  make run"
echo ""
echo "Or find the app in:"
echo "  ~/Library/Developer/Xcode/DerivedData/VoiceInk-*/Build/Products/Debug/VoiceInk.app"
