import UIKit
import XCTest
@testable import ScrollStitchCore

enum TestImageFactory {
    static func stripedImage(width: Int, rows: [UIColor], rowHeight: Int) -> UIImage {
        let size = CGSize(width: width, height: rows.count * rowHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            for (index, color) in rows.enumerated() {
                color.setFill()
                context.fill(CGRect(x: 0, y: index * rowHeight, width: width, height: rowHeight))
            }
        }
    }
}

extension UIImage {
    func hasStripeSequence(_ colors: [UIColor], rowHeight: Int) -> Bool {
        guard let cgImage else { return false }
        for (index, color) in colors.enumerated() {
            let y = index * rowHeight + rowHeight / 2
            guard cgImage.pixelColor(x: 4, y: y)?.isClose(to: color) == true else {
                return false
            }
        }
        return true
    }
}

private extension CGImage {
    func pixelColor(x: Int, y: Int) -> UIColor? {
        guard x >= 0, y >= 0, x < width, y < height else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.translateBy(x: CGFloat(-x), y: CGFloat(y - height + 1))
        context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))

        return UIColor(
            red: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: CGFloat(pixel[3]) / 255
        )
    }
}

private extension UIColor {
    func isClose(to other: UIColor, tolerance: CGFloat = 0.03) -> Bool {
        var r1: CGFloat = 0
        var g1: CGFloat = 0
        var b1: CGFloat = 0
        var a1: CGFloat = 0
        var r2: CGFloat = 0
        var g2: CGFloat = 0
        var b2: CGFloat = 0
        var a2: CGFloat = 0

        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)

        return abs(r1 - r2) <= tolerance
            && abs(g1 - g2) <= tolerance
            && abs(b1 - b2) <= tolerance
            && abs(a1 - a2) <= tolerance
    }
}

/// Synthetic phone screens: a status bar with a changing clock, a fixed
/// navigation bar, scrolling text-like content with a scroll indicator, and a
/// fixed tab bar with a home indicator. Mirrors a real iOS screenshot layout.
enum SyntheticScreen {
    static let width = 300
    static let height = 600
    static let header = 60
    static let footer = 50
    static var contentHeight: Int { height - header - footer }
    /// Columns compared in assertions (the scroll indicator lives to the right).
    static let comparedWidth = 285

    struct Generator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed
        }

        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state >> 33
        }

        mutating func range(_ lower: Int, _ upper: Int) -> Int {
            lower + Int(next() % UInt64(upper - lower))
        }
    }

    /// Grayscale page, row major.
    static func page(height pageHeight: Int, seed: UInt64) -> [UInt8] {
        var generator = Generator(seed: seed)
        var pixels = [UInt8](repeating: 18, count: pageHeight * width)
        var y = 0
        while y < pageHeight {
            let lineHeight = generator.range(10, 22)
            var x = 12
            while x < width - 30 {
                let glyphWidth = generator.range(4, 26)
                if generator.range(0, 10) < 8 {
                    for row in y..<min(pageHeight, y + lineHeight) {
                        for column in x..<min(width, x + glyphWidth) where generator.range(0, 2) == 0 {
                            pixels[row * width + column] = UInt8(generator.range(120, 250))
                        }
                    }
                }
                x += glyphWidth + generator.range(3, 9)
            }
            y += lineHeight + generator.range(6, 30)
        }
        return pixels
    }

    /// One screen showing page rows [offset, offset + contentHeight).
    static func screenPixels(page: [UInt8], offset: Int, clock: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: height * width)
        func fill(_ rows: Range<Int>, _ columns: Range<Int>, _ value: UInt8) {
            for row in rows {
                for column in columns {
                    pixels[row * width + column] = value
                }
            }
        }

        fill(6..<14, 20..<(30 + 7 * clock), 230)
        fill(6..<14, 250..<280, 200)
        fill(20..<60, 0..<width, 50)
        fill(32..<48, 120..<180, 220)
        for row in 0..<contentHeight {
            let source = (offset + row) * width
            let destination = (header + row) * width
            for column in 0..<width {
                pixels[destination + column] = page[source + column]
            }
        }
        let indicatorY = header + (offset / 3) % (contentHeight - 60)
        fill(indicatorY..<(indicatorY + 60), 292..<296, 160)
        fill((height - footer)..<height, 0..<width, 45)
        for x in [40, 130, 220] {
            fill(560..<585, x..<(x + 40), 200)
        }
        fill(592..<596, 100..<200, 255)
        return pixels
    }

    static func screen(page: [UInt8], offset: Int, clock: Int, scale: CGFloat = 1) -> UIImage {
        image(from: screenPixels(page: page, offset: offset, clock: clock), width: width, height: height, scale: scale)
    }

    /// What a perfect stitch of screens at `0...lastOffset` looks like.
    static func expectedPixels(page: [UInt8], firstScreen: [UInt8], lastScreen: [UInt8], lastOffset: Int) -> [UInt8] {
        var pixels = Array(firstScreen[0..<(header * width)])
        pixels += page[0..<((lastOffset + contentHeight) * width)]
        pixels += lastScreen[((height - footer) * width)..<(height * width)]
        return pixels
    }

    static func image(from pixels: [UInt8], width: Int, height: Int, scale: CGFloat = 1) -> UIImage {
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        let bytesPerRow = context.bytesPerRow
        let base = context.data!.assumingMemoryBound(to: UInt8.self)
        for row in 0..<height {
            for column in 0..<width {
                base[row * bytesPerRow + column] = pixels[row * width + column]
            }
        }
        return UIImage(cgImage: context.makeImage()!, scale: scale, orientation: .up)
    }

    static func grayPixels(of image: UIImage) throws -> (width: Int, height: Int, pixels: [UInt8]) {
        let cgImage = try XCTUnwrap(image.cgImage)
        return (cgImage.width, cgImage.height, try FrameSignature.lumaPixels(of: cgImage))
    }

    /// Largest per-pixel difference over the compared columns.
    static func maximumDifference(_ left: [UInt8], _ right: [UInt8], width: Int, height: Int) -> Int {
        var maximum = 0
        for row in 0..<height {
            for column in 0..<comparedWidth {
                let index = row * width + column
                maximum = max(maximum, abs(Int(left[index]) - Int(right[index])))
            }
        }
        return maximum
    }
}
