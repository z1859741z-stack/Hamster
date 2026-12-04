import UIKit

/// Picks the frames of a scrolling screen recording worth stitching.
///
/// Frames are fed one at a time so only a few full-size frames are in memory.
/// Duplicate frames (offset 0) are skipped. While the content keeps scrolling
/// within `advanceFraction` of the content height, only the newest frame is
/// remembered; it is kept once the next frame would scroll too far or loses
/// track, so neighbouring kept frames always overlap well.
public struct ScrollFrameSelector {
    public var matchTolerance: Double
    public var ignoredTrailingColumnFraction: Double
    public var advanceFraction: Double

    public private(set) var inputCount = 0
    public private(set) var keptFrames: [UIImage] = []

    private var targetWidth: Int?
    private var scale: CGFloat = 1
    private var lastKeptSignature: FrameSignature?
    private var pending: (image: UIImage, signature: FrameSignature)?

    public init(
        matchTolerance: Double = 4,
        ignoredTrailingColumnFraction: Double = 0.05,
        advanceFraction: Double = 0.6
    ) {
        self.matchTolerance = matchTolerance
        self.ignoredTrailingColumnFraction = ignoredTrailingColumnFraction
        self.advanceFraction = min(max(advanceFraction, 0.1), 0.9)
    }

    public mutating func add(_ image: UIImage) throws {
        inputCount += 1

        if targetWidth == nil {
            targetWidth = FrameNormalizer.pixelWidth(of: image)
            scale = image.scale
        }

        let cgImage = try FrameNormalizer.cgImage(from: image, targetWidth: targetWidth)
        let frame = UIImage(cgImage: cgImage, scale: scale, orientation: .up)
        let signature = try FrameSignature(
            cgImage: cgImage,
            ignoredTrailingColumnFraction: ignoredTrailingColumnFraction
        )

        guard let lastSignature = lastKeptSignature else {
            keep(frame, signature)
            return
        }

        let matcher = FrameMatcher(tolerance: matchTolerance, maximumOverlapFraction: 0.995)
        var analysis = matcher.analyze(upper: lastSignature, lower: signature)
        if analysis.isDuplicate { return }
        if isSmallStep(analysis) {
            pending = (frame, signature)
            return
        }

        if let waiting = pending {
            pending = nil
            keep(waiting.image, waiting.signature)
            analysis = matcher.analyze(upper: waiting.signature, lower: signature)
            if analysis.isDuplicate { return }
            if isSmallStep(analysis) {
                pending = (frame, signature)
                return
            }
        }

        keep(frame, signature)
    }

    /// Keeps the last remembered frame and returns every kept frame.
    public mutating func finish() -> [UIImage] {
        if let waiting = pending {
            pending = nil
            keep(waiting.image, waiting.signature)
        }
        return keptFrames
    }

    private func isSmallStep(_ analysis: FramePairAnalysis) -> Bool {
        analysis.isMatched && analysis.offset <= Int(Double(analysis.contentHeight) * advanceFraction)
    }

    private mutating func keep(_ image: UIImage, _ signature: FrameSignature) {
        keptFrames.append(image)
        lastKeptSignature = signature
    }
}
