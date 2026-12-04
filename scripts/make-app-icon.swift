// Draws the 1024×1024 app icon (emerald→sky gradient, white trend line — the
// web app's logo). Run: swift scripts/make-app-icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let colors = [CGColor(srgbRed: 16 / 255, green: 185 / 255, blue: 129 / 255, alpha: 1),
              CGColor(srgbRed: 14 / 255, green: 165 / 255, blue: 233 / 255, alpha: 1)] as CFArray
let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])

// trend line (CG origin is bottom-left)
let points = [CGPoint(x: 230, y: 330), CGPoint(x: 430, y: 540), CGPoint(x: 560, y: 430), CGPoint(x: 790, y: 690)]
ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.setLineWidth(78)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.addLines(between: points)
ctx.strokePath()
// arrow head
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.move(to: CGPoint(x: 850, y: 760))
ctx.addLine(to: CGPoint(x: 650, y: 735))
ctx.addLine(to: CGPoint(x: 825, y: 560))
ctx.closePath()
ctx.fillPath()

let url = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png")
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest), "could not write \(url.path)")
print("wrote \(url.path)")
