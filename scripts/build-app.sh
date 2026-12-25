#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="rTracker"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$ICONSET_DIR"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/LICENSE" "$APP_BUNDLE/Contents/Resources/LICENSE.txt"

# Generate Retina macOS AppIcon.icns programmatically with CoreGraphics
echo "Generating Retina AppIcon.icns..."
swift - "$ICONSET_DIR" << 'SWIFT'
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments[1]
let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for item in sizes {
    let s = CGFloat(item.px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: item.px,
        pixelsHigh: item.px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { continue }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let scale = s / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // Rounded dark studio icon background
    let rect = CGRect(x: 44, y: 44, width: 936, height: 936)
    let bgPath = CGPath(roundedRect: rect, cornerWidth: 210, cornerHeight: 210, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.12, green: 0.135, blue: 0.17, alpha: 1.0),
        CGColor(red: 0.055, green: 0.062, blue: 0.082, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
    }

    // 4 Amiga channel vertical grid dividers
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
    ctx.setLineWidth(6)
    for x in [278.0, 512.0, 746.0] {
        ctx.move(to: CGPoint(x: x, y: 140))
        ctx.addLine(to: CGPoint(x: x, y: 884))
    }
    ctx.strokePath()

    // Playhead accent bar
    ctx.setFillColor(CGColor(red: 0.22, green: 0.78, blue: 0.96, alpha: 0.16))
    ctx.addPath(CGPath(roundedRect: CGRect(x: 120, y: 710, width: 784, height: 64), cornerWidth: 16, cornerHeight: 16, transform: nil))
    ctx.fillPath()

    // Paula Oscilloscope Waveform
    let pts: [CGPoint] = [
        CGPoint(x: 110, y: 512),
        CGPoint(x: 210, y: 512),
        CGPoint(x: 265, y: 714),
        CGPoint(x: 340, y: 309),
        CGPoint(x: 420, y: 759),
        CGPoint(x: 512, y: 334),
        CGPoint(x: 605, y: 704),
        CGPoint(x: 690, y: 364),
        CGPoint(x: 765, y: 629),
        CGPoint(x: 825, y: 512),
        CGPoint(x: 914, y: 512)
    ]
    ctx.saveGState()
    ctx.setLineWidth(48)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: pts[0])
    for p in pts.dropFirst() { ctx.addLine(to: p) }
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let waveColors = [
        CGColor(red: 0.22, green: 0.78, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.24, green: 0.84, blue: 0.58, alpha: 1.0),
        CGColor(red: 0.98, green: 0.72, blue: 0.28, alpha: 1.0)
    ] as CFArray
    if let wGrad = CGGradient(colorsSpace: cs, colors: waveColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(wGrad, start: CGPoint(x: 110, y: 512), end: CGPoint(x: 914, y: 512), options: [])
    }
    ctx.restoreGState()

    // Amiga LED dot
    ctx.setFillColor(CGColor(red: 0.96, green: 0.34, blue: 0.38, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: 816, y: 810, width: 48, height: 48))

    // Outer subtle border
    ctx.resetClip()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.setLineWidth(14)
    ctx.addPath(bgPath)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: "\(outDir)/\(item.name)"))
    }
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>rTracker</string>
    <key>CFBundleDisplayName</key>
    <string>rTracker</string>
    <key>CFBundleIdentifier</key>
    <string>com.rtracker.macos</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2.2</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>rTracker</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © Robert Gustavsson</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSMultipleInstancesProhibited</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>rTracker uses the microphone or audio input to sample live audio into 8-bit tracker sample slots.</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Tracker Module</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>mod</string>
                <string>MOD</string>
                <string>med</string>
                <string>MED</string>
                <string>xm</string>
                <string>XM</string>
                <string>s3m</string>
                <string>S3M</string>
            </array>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
        </dict>
    </array>
</dict>
</plist>
EOF

echo "Built $APP_BUNDLE (with Retina AppIcon.icns)"
echo "Run with: open \"$APP_BUNDLE\""
