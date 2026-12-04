import XCTest
import UIKit
@testable import ScrollStitchCore

final class StitchPlanTests: XCTestCase {
    private func stripedPair() -> (UIImage, UIImage) {
        let top = TestImageFactory.stripedImage(
            width: 24,
            rows: [.red, .green, .blue, .yellow],
            rowHeight: 10
        )
        let bottom = TestImageFactory.stripedImage(
            width: 24,
            rows: [.blue, .yellow, .purple, .orange],
            rowHeight: 10
        )
        return (top, bottom)
    }

    private func stripedPlan() -> StitchPlan {
        let (top, bottom) = stripedPair()
        return StitchPlan(
            sourceImages: [top, bottom],
            seams: [StitchSeam(pairIndex: 0, cutInUpper: 40, startInLower: 20, offset: 20)]
        )
    }

    func testRendersSegmentsAtSeams() throws {
        let image = try stripedPlan().render()

        XCTAssertEqual(image.size.width, 24)
        XCTAssertEqual(image.size.height, 60)
        XCTAssertTrue(image.hasStripeSequence([UIColor.red, .green, .blue, .yellow, .purple, .orange], rowHeight: 10))
    }

    func testSegmentsUseUpperCutAndLowerStart() throws {
        var plan = stripedPlan()
        plan.seams[0].cutInUpper = 35
        plan.seams[0].startInLower = 15

        XCTAssertEqual(try plan.segments(), [
            StitchSegment(frameIndex: 0, startY: 0, endY: 35),
            StitchSegment(frameIndex: 1, startY: 15, endY: 40)
        ])
    }

    func testPlanRerendersWithCropBounds() throws {
        var plan = stripedPlan()
        plan.topCrop = 10
        plan.bottomCrop = 10
        let cropped = try plan.render()

        XCTAssertEqual(cropped.size.width, 24)
        XCTAssertEqual(cropped.size.height, 40)
    }

    func testPlanRerendersWithManualSeamAdjustment() throws {
        var plan = stripedPlan()
        plan.seams[0].manualAdjustment = 5
        let adjusted = try plan.render()

        XCTAssertEqual(adjusted.size.height, 55)
    }

    func testUnmatchedSeamsAreReported() {
        var plan = stripedPlan()
        plan.seams[0].isMatched = false

        XCTAssertEqual(plan.unmatchedPairIndices, [0])
    }

    func testPlanThrowsWhenSeamCountDoesNotMatchSourceImages() {
        let (top, bottom) = stripedPair()
        let plan = StitchPlan(sourceImages: [top, bottom], seams: [])

        XCTAssertThrowsError(try plan.render()) { error in
            XCTAssertEqual(
                error as? StitchingError,
                .invalidStitchPlan(.seamCountMismatch(expected: 1, actual: 0))
            )
        }
    }

    func testPlanThrowsWhenManualSeamAdjustmentExceedsAvailableHeight() {
        var plan = stripedPlan()
        plan.seams[0].manualAdjustment = 50

        XCTAssertThrowsError(try plan.render()) { error in
            XCTAssertEqual(
                error as? StitchingError,
                .invalidStitchPlan(.overlapExceedsAvailableHeight(pairIndex: 0, overlapHeight: 70, maximumOverlap: 40))
            )
        }
    }
}
