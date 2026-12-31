#!/usr/bin/env bash
# Regenerates AppIcon.png (1024x1024, with Apple-style margin) from ikon.svg.
# Run this after changing ikon.svg and commit the resulting AppIcon.png.
# (build.sh uses the PNG, so building also works where Quick Look is unavailable,
# e.g. inside Homebrew's build sandbox.)
set -euo pipefail
cd "$(dirname "$0")"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Apple icon grid: the artwork is 824 of 1024 px, centered (100 px margin).
# The SVG's own rounded clip is left out here; the mask below sets the shape.
perl -0pe 's/ clip-path="url\(#squircle\)"//; s/(<svg\b[^>]*>)/$1\n<g transform="translate(100 100) scale(0.8046875)">/; s/<\/svg>\s*$/<\/g>\n<\/svg>\n/' \
    ikon.svg > "$WORK/ikon.svg"
qlmanage -t -s 1024 -o "$WORK" "$WORK/ikon.svg" >/dev/null 2>&1
[ -f "$WORK/ikon.svg.png" ] || { echo "Could not render ikon.svg" >&2; exit 1; }

# Quick Look fills transparent areas with white, and macOS 26 then shows the icon inside a
# white frame. Mask with the system icon shape so the margin is transparent.
cat > "$WORK/mask.swift" <<'SWIFT'
import AppKit

let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
guard let source = NSBitmapImageRep(data: try Data(contentsOf: input))?.cgImage,
      let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fatalError("Could not read \(input.path)") }
context.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                       cornerWidth: 185, cornerHeight: 185, transform: nil))
context.clip()
context.draw(source, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: output)
SWIFT
swiftc -o "$WORK/mask" "$WORK/mask.swift"
"$WORK/mask" "$WORK/ikon.svg.png" AppIcon.png
echo "Updated AppIcon.png"
