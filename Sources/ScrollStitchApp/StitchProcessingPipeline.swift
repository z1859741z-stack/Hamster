import Foundation
import ScrollStitchCore
import UIKit

typealias StitchProcessingOperation = @Sendable (StitchProcessingRequest) async throws -> StitchProcessingOutput

struct StitchProcessingRequest: @unchecked Sendable {
    enum Source: @unchecked Sendable {
        case screenshots([UIImage])
        case recording(URL)
    }

    let source: Source
    let matchTolerance: Double
    let frameInterval: Double
    let maximumFrameCount: Double

    var sourceImages: [UIImage] {
        switch source {
        case .screenshots(let images): images
        case .recording: []
        }
    }
}

struct StitchProcessingOutput: @unchecked Sendable {
    let resultImage: UIImage
    let stitchPlan: StitchPlan
    let sourceFrameCount: Int
    let keptFrameCount: Int
    var droppedDuplicateCount: Int = 0
    var unmatchedPairIndices: [Int] = []
    var isTruncated: Bool = false
}

struct StitchProcessingPipeline {
    static func process(_ request: StitchProcessingRequest) async throws -> StitchProcessingOutput {
        switch request.source {
        case .screenshots(let images):
            let stitcher = VerticalStitcher(
                matchTolerance: request.matchTolerance,
                maximumOverlapFraction: 0.95
            )
            let result = try stitcher.stitchWithPlan(images)
            return StitchProcessingOutput(
                resultImage: result.image,
                stitchPlan: result.plan,
                sourceFrameCount: images.count,
                keptFrameCount: result.plan.sourceImages.count,
                droppedDuplicateCount: result.droppedFrameIndices.count,
                unmatchedPairIndices: result.unmatchedPairIndices,
                isTruncated: result.isTruncated
            )

        case .recording(let url):
            let policy = VideoFrameSamplingPolicy(
                interval: request.frameInterval,
                maximumFrameCount: Int(request.maximumFrameCount)
            )
            let extraction = try await VideoFrameExtractor().extractScrollFrames(
                from: url,
                policy: policy,
                matchTolerance: request.matchTolerance
            )

            let stitcher = VerticalStitcher(
                matchTolerance: request.matchTolerance,
                maximumOverlapFraction: 0.995
            )
            let result = try stitcher.stitchWithPlan(extraction.keptFrames)
            return StitchProcessingOutput(
                resultImage: result.image,
                stitchPlan: result.plan,
                sourceFrameCount: extraction.sourceFrameCount,
                keptFrameCount: result.plan.sourceImages.count,
                droppedDuplicateCount: 0,
                unmatchedPairIndices: result.unmatchedPairIndices,
                isTruncated: result.isTruncated
            )
        }
    }
}
