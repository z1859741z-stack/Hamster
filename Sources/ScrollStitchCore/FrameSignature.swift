import CoreGraphics
import UIKit

/// Per-row luminance signatures of one frame, measured in pixels.
///
/// Every row is reduced to a handful of column bins (mean luma per bin). The
/// trailing columns are ignored so a scroll indicator does not break matching.
public struct FrameSignature: Sendable {
    public let width: Int
    public let height: Int
    let coarseBins: Int
    let fineBins: Int
    /// height * coarseBins values, row major.
    let coarse: [Float]
    /// height * fineBins values, row major.
    let fine: [Float]

    public init(cgImage: CGImage, ignoredTrailingColumnFraction: Double = 0.05) throws {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            throw StitchingError.imageRenderingFailed
        }

        let luma = try FrameSignature.lumaPixels(of: cgImage)
        let ignored = Int(Double(width) * min(max(ignoredTrailingColumnFraction, 0), 0.5))
        let usedWidth = max(1, width - ignored)
        let fineBins = min(64, usedWidth)
        let coarseBins = max(1, fineBins / 4)

        var binStarts = [Int](repeating: 0, count: fineBins + 1)
        for index in 0...fineBins {
            binStarts[index] = index * usedWidth / fineBins
        }

        var fine = [Float](repeating: 0, count: height * fineBins)
        var coarse = [Float](repeating: 0, count: height * coarseBins)
        var coarseSums = [Int](repeating: 0, count: coarseBins)
        var coarseCounts = [Int](repeating: 0, count: coarseBins)

        luma.withUnsafeBufferPointer { pixels in
            for y in 0..<height {
                let rowStart = y * width
                for index in 0..<coarseBins {
                    coarseSums[index] = 0
                    coarseCounts[index] = 0
                }

                for bin in 0..<fineBins {
                    let start = binStarts[bin]
                    let end = max(start + 1, binStarts[bin + 1])
                    var sum = 0
                    var x = start
                    while x < end {
                        sum += Int(pixels[rowStart + x])
                        x += 1
                    }
                    let count = end - start
                    fine[y * fineBins + bin] = Float(sum) / Float(count)

                    let coarseIndex = min(coarseBins - 1, bin * coarseBins / fineBins)
                    coarseSums[coarseIndex] += sum
                    coarseCounts[coarseIndex] += count
                }

                for index in 0..<coarseBins {
                    coarse[y * coarseBins + index] = Float(coarseSums[index]) / Float(max(1, coarseCounts[index]))
                }
            }
        }

        self.width = width
        self.height = height
        self.coarseBins = coarseBins
        self.fineBins = fineBins
        self.coarse = coarse
        self.fine = fine
    }

    /// 8-bit grayscale pixels, top row first.
    static func lumaPixels(of cgImage: CGImage) throws -> [UInt8] {
        let width = cgImage.width
        let height = cgImage.height
        var data = [UInt8](repeating: 0, count: width * height)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else {
                return false
            }
            context.interpolationQuality = .none
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard drawn else {
            throw StitchingError.imageRenderingFailed
        }
        return data
    }
}

/// Converts any UIImage into an upright CGImage measured in pixels, optionally
/// resized to a target pixel width.
enum FrameNormalizer {
    static func pixelWidth(of image: UIImage) -> Int {
        if image.imageOrientation == .up, let cgImage = image.cgImage {
            return cgImage.width
        }
        return max(1, Int((image.size.width * image.scale).rounded()))
    }

    static func cgImage(from image: UIImage, targetWidth: Int?) throws -> CGImage {
        if image.imageOrientation == .up,
           let cgImage = image.cgImage,
           targetWidth == nil || cgImage.width == targetWidth {
            return cgImage
        }

        let sourceWidth = max(1, image.size.width * image.scale)
        let sourceHeight = max(1, image.size.height * image.scale)
        let width = targetWidth ?? Int(sourceWidth.rounded())
        let height = max(1, Int((sourceHeight * CGFloat(width) / sourceWidth).rounded()))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        }

        guard let cgImage = rendered.cgImage else {
            throw StitchingError.imageRenderingFailed
        }
        return cgImage
    }
}
