import XCTest
import UIKit
@testable import ScrollStitchCore

final class VerticalStitcherTests: XCTestCase {
    private typealias Screen = SyntheticScreen

    func testStitchesScreensWithFixedHeaderAndFooter() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let offsets = [0, 300, 620]
        let screens = offsets.enumerated().map { index, offset in
            Screen.screenPixels(page: page, offset: offset, clock: index)
        }
        let images = screens.map { Screen.image(from: $0, width: Screen.width, height: Screen.height) }

        let result = try VerticalStitcher().stitchWithPlan(images)

        XCTAssertEqual(result.plan.seams.map(\.offset), [300, 320])
        XCTAssertTrue(result.plan.seams.allSatisfy(\.isMatched))
        XCTAssertTrue(result.unmatchedPairIndices.isEmpty)
        XCTAssertTrue(result.droppedFrameIndices.isEmpty)

        let output = try Screen.grayPixels(of: result.image)
        let expectedHeight = Screen.header + offsets[2] + Screen.contentHeight + Screen.footer
        XCTAssertEqual(output.width, Screen.width)
        XCTAssertEqual(output.height, expectedHeight)

        let expected = Screen.expectedPixels(
            page: page,
            firstScreen: screens[0],
            lastScreen: screens[2],
            lastOffset: offsets[2]
        )
        XCTAssertLessThanOrEqual(
            Screen.maximumDifference(output.pixels, expected, width: Screen.width, height: expectedHeight),
            12
        )
    }

    func testDetectsFixedBarsBetweenFrames() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let upper = try signature(Screen.screen(page: page, offset: 0, clock: 0))
        let lower = try signature(Screen.screen(page: page, offset: 300, clock: 4))

        let analysis = FrameMatcher().analyze(upper: upper, lower: lower)

        XCTAssertTrue(analysis.isMatched)
        XCTAssertEqual(analysis.offset, 300)
        XCTAssertGreaterThanOrEqual(analysis.topFixedHeight, Screen.header)
        XCTAssertGreaterThanOrEqual(analysis.bottomFixedHeight, Screen.footer)
        XCTAssertLessThan(analysis.topFixedHeight, Screen.header + 20)
        XCTAssertLessThan(analysis.bottomFixedHeight, Screen.footer + 20)
    }

    func testDropsDuplicateFrameWithChangedClock() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let images = [
            Screen.screen(page: page, offset: 0, clock: 0),
            Screen.screen(page: page, offset: 0, clock: 5),
            Screen.screen(page: page, offset: 300, clock: 1)
        ]

        let result = try VerticalStitcher().stitchWithPlan(images)

        XCTAssertEqual(result.droppedFrameIndices, [1])
        XCTAssertEqual(result.plan.sourceImages.count, 2)
        XCTAssertEqual(result.plan.seams.map(\.offset), [300])
        XCTAssertEqual(try Screen.grayPixels(of: result.image).height, Screen.height + 300)
    }

    func testJoinsUnrelatedFramesInsteadOfFailing() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let other = Screen.page(height: 1_600, seed: 7)
        let images = [
            Screen.screen(page: page, offset: 0, clock: 0),
            Screen.screen(page: other, offset: 400, clock: 1)
        ]

        let result = try VerticalStitcher().stitchWithPlan(images)

        XCTAssertEqual(result.unmatchedPairIndices, [0])
        XCTAssertFalse(result.plan.seams[0].isMatched)
        let height = try Screen.grayPixels(of: result.image).height
        XCTAssertGreaterThan(height, Screen.height)
        XCTAssertLessThanOrEqual(height, Screen.height * 2)
    }

    func testRequiresOverlapThrowsForUnrelatedFrames() {
        let page = Screen.page(height: 1_600, seed: 42)
        let other = Screen.page(height: 1_600, seed: 7)
        let images = [
            Screen.screen(page: page, offset: 0, clock: 0),
            Screen.screen(page: other, offset: 400, clock: 1)
        ]

        XCTAssertThrowsError(try VerticalStitcher(requiresOverlap: true).stitch(images)) { error in
            XCTAssertEqual(error as? StitchingError, .insufficientOverlap(pairIndex: 0))
        }
    }

    func testFindsSmallVideoLikeOffsets() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let offsets = [0, 40, 80]
        let screens = offsets.enumerated().map { index, offset in
            Screen.screenPixels(page: page, offset: offset, clock: index)
        }
        let images = screens.map { Screen.image(from: $0, width: Screen.width, height: Screen.height) }

        let result = try VerticalStitcher(maximumOverlapFraction: 0.995).stitchWithPlan(images)

        XCTAssertEqual(result.plan.seams.map(\.offset), [40, 40])
        let output = try Screen.grayPixels(of: result.image)
        XCTAssertEqual(output.height, Screen.height + 80)
        let expected = Screen.expectedPixels(page: page, firstScreen: screens[0], lastScreen: screens[2], lastOffset: 80)
        XCTAssertLessThanOrEqual(
            Screen.maximumDifference(output.pixels, expected, width: Screen.width, height: output.height),
            12
        )
    }

    func testWorksInPixelsAndKeepsSourceScale() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let images = [
            Screen.screen(page: page, offset: 0, clock: 0, scale: 3),
            Screen.screen(page: page, offset: 300, clock: 1, scale: 3)
        ]

        let result = try VerticalStitcher().stitchWithPlan(images)

        XCTAssertEqual(result.image.scale, 3)
        XCTAssertEqual(result.image.cgImage?.width, Screen.width)
        XCTAssertEqual(result.image.cgImage?.height, Screen.height + 300)
        XCTAssertEqual(result.image.size.height, CGFloat(Screen.height + 300) / 3, accuracy: 0.01)
    }

    func testCapsOutputHeight() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let images = [
            Screen.screen(page: page, offset: 0, clock: 0),
            Screen.screen(page: page, offset: 300, clock: 1)
        ]

        let result = try VerticalStitcher(maximumOutputHeight: 700).stitchWithPlan(images)

        XCTAssertTrue(result.isTruncated)
        XCTAssertEqual(result.image.cgImage?.height, 700)
    }

    func testSingleImageIsReturnedUnchanged() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        let result = try VerticalStitcher().stitchWithPlan([Screen.screen(page: page, offset: 0, clock: 0)])

        XCTAssertTrue(result.plan.seams.isEmpty)
        XCTAssertEqual(result.image.cgImage?.height, Screen.height)
    }

    func testEmptyInputThrows() {
        XCTAssertThrowsError(try VerticalStitcher().stitch([])) { error in
            XCTAssertEqual(error as? StitchingError, .emptyInput)
        }
    }

    private func signature(_ image: UIImage) throws -> FrameSignature {
        try FrameSignature(cgImage: XCTUnwrap(image.cgImage))
    }
}
