import UIKit

public struct StitchResult {
    public let image: UIImage
    public let plan: StitchPlan
    /// Indices (in the input array) of frames dropped as duplicates.
    public let droppedFrameIndices: [Int]
    /// Set when the output was cut at `plan.maximumOutputHeight`.
    public let isTruncated: Bool

    public init(image: UIImage, plan: StitchPlan, droppedFrameIndices: [Int] = [], isTruncated: Bool = false) {
        self.image = image
        self.plan = plan
        self.droppedFrameIndices = droppedFrameIndices
        self.isTruncated = isTruncated
    }

    /// Seams (pair indices of kept frames) where no overlap was found.
    public var unmatchedPairIndices: [Int] {
        plan.unmatchedPairIndices
    }
}

/// Where one frame hands over to the next. All values are pixel rows.
public struct StitchSeam: Equatable, Sendable {
    public let pairIndex: Int
    /// Row in the upper frame where its part of the output ends.
    public var cutInUpper: Int
    /// Row in the lower frame where its part of the output starts.
    public var startInLower: Int
    /// Detected scroll offset in pixels (0 when not matched).
    public var offset: Int
    /// False when no overlap was found and the frames were joined directly.
    public var isMatched: Bool
    /// Manual correction in pixels. Negative keeps more of the lower frame.
    public var manualAdjustment: Int

    public init(
        pairIndex: Int,
        cutInUpper: Int,
        startInLower: Int,
        offset: Int = 0,
        isMatched: Bool = true,
        manualAdjustment: Int = 0
    ) {
        self.pairIndex = pairIndex
        self.cutInUpper = cutInUpper
        self.startInLower = startInLower
        self.offset = offset
        self.isMatched = isMatched
        self.manualAdjustment = manualAdjustment
    }

    public var effectiveStartInLower: Int {
        max(0, startInLower + manualAdjustment)
    }
}

/// One vertical slice of a source frame, in pixels.
public struct StitchSegment: Equatable, Sendable {
    public let frameIndex: Int
    public let startY: Int
    public let endY: Int

    public var height: Int { endY - startY }
}

public struct RenderedStitch {
    public let image: UIImage
    public let isTruncated: Bool
    public let fullPixelHeight: Int
}

public struct StitchPlan {
    public var sourceImages: [UIImage]
    public var seams: [StitchSeam]
    /// Pixels removed from the top of the stitched image.
    public var topCrop: CGFloat
    /// Pixels removed from the bottom of the stitched image.
    public var bottomCrop: CGFloat
    /// Output is cut at this many pixel rows to keep memory bounded.
    public var maximumOutputHeight: Int

    public init(
        sourceImages: [UIImage],
        seams: [StitchSeam],
        topCrop: CGFloat = 0,
        bottomCrop: CGFloat = 0,
        maximumOutputHeight: Int = VerticalStitcher.defaultMaximumOutputHeight
    ) {
        self.sourceImages = sourceImages
        self.seams = seams
        self.topCrop = max(0, topCrop)
        self.bottomCrop = max(0, bottomCrop)
        self.maximumOutputHeight = max(1, maximumOutputHeight)
    }

    public var unmatchedPairIndices: [Int] {
        seams.filter { !$0.isMatched }.map(\.pairIndex)
    }

    public func render() throws -> UIImage {
        try renderDetailed().image
    }

    public func segments() throws -> [StitchSegment] {
        guard !sourceImages.isEmpty else {
            throw StitchingError.emptyInput
        }

        let expectedSeamCount = sourceImages.count - 1
        guard seams.count == expectedSeamCount else {
            throw StitchingError.invalidStitchPlan(.seamCountMismatch(
                expected: expectedSeamCount,
                actual: seams.count
            ))
        }

        let heights = try sourceImages.map { try pixelHeight(of: $0) }
        var segments: [StitchSegment] = []

        for index in sourceImages.indices {
            let height = heights[index]
            let start = index == 0 ? 0 : seams[index - 1].effectiveStartInLower
            let end = index == sourceImages.count - 1 ? height : min(max(0, seams[index].cutInUpper), height)

            if index > 0, start > end {
                let seam = seams[index - 1]
                throw StitchingError.invalidStitchPlan(.overlapExceedsAvailableHeight(
                    pairIndex: seam.pairIndex,
                    overlapHeight: start,
                    maximumOverlap: end
                ))
            }

            if end > start {
                segments.append(StitchSegment(frameIndex: index, startY: start, endY: end))
            }
        }

        return segments
    }

    public func renderDetailed() throws -> RenderedStitch {
        let segments = try segments()
        let cgImages = try sourceImages.map { image -> CGImage in
            try FrameNormalizer.cgImage(from: image, targetWidth: nil)
        }

        let width = cgImages.map(\.width).max() ?? 1
        let fullHeight = segments.reduce(0) { $0 + $1.height }
        let top = min(Int(topCrop.rounded()), max(0, fullHeight - 1))
        let bottom = min(Int(bottomCrop.rounded()), max(0, fullHeight - top - 1))
        let visibleHeight = max(1, fullHeight - top - bottom)
        let outputHeight = min(visibleHeight, maximumOutputHeight)

        let colorSpace: CGColorSpace
        if let space = cgImages.first?.colorSpace, space.model == .rgb {
            colorSpace = space
        } else {
            colorSpace = CGColorSpaceCreateDeviceRGB()
        }

        guard let context = CGContext(
            data: nil,
            width: width,
            height: outputHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) ?? CGContext(
            data: nil,
            width: width,
            height: outputHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw StitchingError.imageRenderingFailed
        }

        context.interpolationQuality = .none
        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: outputHeight))

        // Visible window in stitched coordinates: [top, top + outputHeight).
        let windowStart = top
        let windowEnd = top + outputHeight
        var cursor = 0

        for segment in segments {
            let segmentStart = cursor
            let segmentEnd = cursor + segment.height
            cursor = segmentEnd

            let drawStart = max(segmentStart, windowStart)
            let drawEnd = min(segmentEnd, windowEnd)
            guard drawEnd > drawStart else { continue }

            let source = cgImages[segment.frameIndex]
            let sourceY = segment.startY + (drawStart - segmentStart)
            let rows = drawEnd - drawStart
            guard let slice = source.cropping(to: CGRect(x: 0, y: sourceY, width: source.width, height: rows)) else {
                throw StitchingError.imageRenderingFailed
            }

            let destinationTop = drawStart - windowStart
            context.draw(slice, in: CGRect(
                x: 0,
                y: outputHeight - destinationTop - rows,
                width: slice.width,
                height: rows
            ))
        }

        guard let output = context.makeImage() else {
            throw StitchingError.imageRenderingFailed
        }

        let scale = sourceImages.first?.scale ?? 1
        return RenderedStitch(
            image: UIImage(cgImage: output, scale: scale, orientation: .up),
            isTruncated: outputHeight < visibleHeight,
            fullPixelHeight: fullHeight
        )
    }

    private func pixelHeight(of image: UIImage) throws -> Int {
        if image.imageOrientation == .up, let cgImage = image.cgImage {
            return cgImage.height
        }
        return max(1, Int((image.size.height * image.scale).rounded()))
    }
}
