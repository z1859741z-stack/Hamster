import UIKit

public enum StitchPlanValidationError: Equatable, Sendable {
    case seamCountMismatch(expected: Int, actual: Int)
    case overlapExceedsAvailableHeight(pairIndex: Int, overlapHeight: Int, maximumOverlap: Int)
}

public enum StitchingError: Error, Equatable {
    case emptyInput
    case imageRenderingFailed
    case incompatibleWidths(pairIndex: Int)
    case insufficientOverlap(pairIndex: Int)
    case invalidStitchPlan(StitchPlanValidationError)
}

/// Stitches vertically scrolled screenshots or video frames.
///
/// Works in pixels. For every neighbouring pair it detects fixed header/footer
/// bars, finds the scroll offset inside the content area, drops duplicate frames
/// and places the seam in the middle of the matching overlap. The first frame
/// keeps its header and the last frame keeps its footer. A pair without a
/// reliable overlap is joined directly and reported in the plan instead of
/// failing the whole stitch.
public struct VerticalStitcher {
    public static let defaultMaximumOutputHeight = 40_000

    /// Luma tolerance (0-255) for treating two pixel rows as equal.
    public var matchTolerance: Double
    /// Right-hand columns ignored while matching (scroll indicator).
    public var ignoredTrailingColumnFraction: Double
    /// Largest overlap allowed, as a fraction of the content area height.
    public var maximumOverlapFraction: Double
    /// Output rows are capped at this value to bound memory.
    public var maximumOutputHeight: Int
    /// Throw `insufficientOverlap` instead of joining a pair directly.
    public var requiresOverlap: Bool

    public init(
        matchTolerance: Double = 4,
        ignoredTrailingColumnFraction: Double = 0.05,
        maximumOverlapFraction: Double = 0.95,
        maximumOutputHeight: Int = VerticalStitcher.defaultMaximumOutputHeight,
        requiresOverlap: Bool = false
    ) {
        self.matchTolerance = matchTolerance
        self.ignoredTrailingColumnFraction = ignoredTrailingColumnFraction
        self.maximumOverlapFraction = maximumOverlapFraction
        self.maximumOutputHeight = maximumOutputHeight
        self.requiresOverlap = requiresOverlap
    }

    public func stitch(_ images: [UIImage]) throws -> UIImage {
        try stitchWithPlan(images).image
    }

    public func stitchWithPlan(_ images: [UIImage]) throws -> StitchResult {
        guard let first = images.first else {
            throw StitchingError.emptyInput
        }

        let targetWidth = FrameNormalizer.pixelWidth(of: first)
        let scale = first.scale
        var frames: [UIImage] = []
        var signatures: [FrameSignature] = []
        frames.reserveCapacity(images.count)
        signatures.reserveCapacity(images.count)

        for image in images {
            let cgImage = try FrameNormalizer.cgImage(from: image, targetWidth: targetWidth)
            frames.append(UIImage(cgImage: cgImage, scale: scale, orientation: .up))
            signatures.append(try FrameSignature(
                cgImage: cgImage,
                ignoredTrailingColumnFraction: ignoredTrailingColumnFraction
            ))
        }

        let matcher = FrameMatcher(tolerance: matchTolerance, maximumOverlapFraction: maximumOverlapFraction)
        var keptIndices: [Int] = [0]
        var droppedIndices: [Int] = []
        var seams: [StitchSeam] = []

        for index in images.indices.dropFirst() {
            guard let previous = keptIndices.last else { continue }
            let analysis = matcher.analyze(upper: signatures[previous], lower: signatures[index])

            if analysis.isDuplicate {
                droppedIndices.append(index)
                continue
            }

            let pairIndex = keptIndices.count - 1
            if !analysis.isMatched && requiresOverlap {
                throw StitchingError.insufficientOverlap(pairIndex: pairIndex)
            }

            seams.append(StitchSeam(
                pairIndex: pairIndex,
                cutInUpper: analysis.cutInUpper,
                startInLower: analysis.startInLower,
                offset: analysis.offset,
                isMatched: analysis.isMatched
            ))
            keptIndices.append(index)
        }

        let plan = StitchPlan(
            sourceImages: keptIndices.map { frames[$0] },
            seams: seams,
            maximumOutputHeight: maximumOutputHeight
        )
        let rendered = try plan.renderDetailed()

        return StitchResult(
            image: rendered.image,
            plan: plan,
            droppedFrameIndices: droppedIndices,
            isTruncated: rendered.isTruncated
        )
    }
}
