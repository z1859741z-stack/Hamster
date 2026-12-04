import XCTest
import UIKit
@testable import ScrollStitchCore

final class ScrollFrameSelectorTests: XCTestCase {
    private typealias Screen = SyntheticScreen

    func testKeepsFewOverlappingFramesFromDenseRecording() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        var frames: [[UInt8]] = []
        for (index, offset) in stride(from: 0, through: 900, by: 30).enumerated() {
            frames.append(Screen.screenPixels(page: page, offset: offset, clock: index % 10))
            if index % 7 == 0 {
                frames.append(Screen.screenPixels(page: page, offset: offset, clock: (index + 3) % 10))
            }
        }

        var selector = ScrollFrameSelector()
        for pixels in frames {
            try selector.add(Screen.image(from: pixels, width: Screen.width, height: Screen.height))
        }
        let kept = selector.finish()

        XCTAssertEqual(selector.inputCount, frames.count)
        XCTAssertGreaterThanOrEqual(kept.count, 4)
        XCTAssertLessThan(kept.count, 10)

        let result = try VerticalStitcher(maximumOverlapFraction: 0.995).stitchWithPlan(kept)
        XCTAssertTrue(result.unmatchedPairIndices.isEmpty)

        let output = try Screen.grayPixels(of: result.image)
        XCTAssertEqual(output.height, 900 + Screen.height)
        let firstScreen = try XCTUnwrap(frames.first)
        let lastScreen = try XCTUnwrap(frames.last)
        let expected = Screen.expectedPixels(
            page: page,
            firstScreen: firstScreen,
            lastScreen: lastScreen,
            lastOffset: 900
        )
        XCTAssertLessThanOrEqual(
            Screen.maximumDifference(output.pixels, expected, width: Screen.width, height: output.height),
            12
        )
    }

    func testSkipsStaticFrames() throws {
        let page = Screen.page(height: 1_600, seed: 42)
        var selector = ScrollFrameSelector()
        for clock in 0..<5 {
            try selector.add(Screen.screen(page: page, offset: 0, clock: clock))
        }

        XCTAssertEqual(selector.finish().count, 1)
    }
}
