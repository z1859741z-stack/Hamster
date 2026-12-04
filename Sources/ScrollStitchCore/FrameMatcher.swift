import Foundation

/// How two consecutive frames relate to each other.
public struct FramePairAnalysis: Equatable, Sendable {
    /// The lower frame shows the same content as the upper one (offset 0).
    public var isDuplicate: Bool
    /// A reliable scroll offset was found.
    public var isMatched: Bool
    /// How many pixel rows the content of the lower frame moved up.
    public var offset: Int
    /// Rows at the top that stay fixed between both frames (status / navigation bar).
    public var topFixedHeight: Int
    /// Rows at the bottom that stay fixed between both frames (tab bar / home indicator).
    public var bottomFixedHeight: Int
    /// Height of the scrolling content area used for matching.
    public var contentHeight: Int
    /// Row in the upper frame where its contribution ends.
    public var cutInUpper: Int
    /// Row in the lower frame where its contribution starts.
    public var startInLower: Int
}

/// Finds fixed header/footer bars and the vertical scroll offset between two frames.
public struct FrameMatcher: Sendable {
    /// Luma tolerance for treating two rows as equal (0-255 scale).
    public var tolerance: Float
    /// Largest overlap allowed, as a fraction of the content area height.
    public var maximumOverlapFraction: Double

    public init(tolerance: Double = 4, maximumOverlapFraction: Double = 0.95) {
        self.tolerance = Float(max(0.5, tolerance))
        self.maximumOverlapFraction = min(max(maximumOverlapFraction, 0.1), 0.999)
    }

    public func analyze(upper: FrameSignature, lower: FrameSignature) -> FramePairAnalysis {
        let upperHeight = upper.height
        let lowerHeight = lower.height
        let commonHeight = min(upperHeight, lowerHeight)
        let bins = min(upper.fineBins, lower.fineBins)
        let coarseBins = min(upper.coarseBins, lower.coarseBins)

        func fineEqual(_ upperRow: Int, _ lowerRow: Int) -> Bool {
            rowsEqual(upper.fine, upperRow * upper.fineBins, lower.fine, lowerRow * lower.fineBins, bins)
        }

        // Rows compared at the same position (top aligned / bottom aligned).
        var sameFromTop = [Bool](repeating: false, count: commonHeight)
        var sameFromBottom = [Bool](repeating: false, count: commonHeight)
        for index in 0..<commonHeight {
            sameFromTop[index] = fineEqual(index, index)
            sameFromBottom[index] = fineEqual(upperHeight - 1 - index, lowerHeight - 1 - index)
        }

        // Rows of the lower frame that carry vertical detail (text, edges).
        var textured = [Bool](repeating: false, count: lowerHeight)
        if lowerHeight > 1 {
            for y in 1..<lowerHeight {
                textured[y] = !rowsEqual(lower.fine, y * lower.fineBins, lower.fine, (y - 1) * lower.fineBins, lower.fineBins)
            }
        }

        let statusZone = Int(Double(commonHeight) * 0.07)

        // Duplicate frame: everything below the status bar is unchanged.
        if upperHeight == lowerHeight, commonHeight > statusZone {
            var equalRows = 0
            var texturedRows = 0
            var texturedEqual = 0
            for y in statusZone..<commonHeight {
                if sameFromTop[y] { equalRows += 1 }
                if textured[y] {
                    texturedRows += 1
                    if sameFromTop[y] { texturedEqual += 1 }
                }
            }
            let rows = commonHeight - statusZone
            let allRatio = Double(equalRows) / Double(max(1, rows))
            let texturedRatio = texturedRows == 0 ? 1 : Double(texturedEqual) / Double(texturedRows)
            if allRatio >= 0.97 && texturedRatio >= 0.9 {
                return FramePairAnalysis(
                    isDuplicate: true,
                    isMatched: true,
                    offset: 0,
                    topFixedHeight: 0,
                    bottomFixedHeight: 0,
                    contentHeight: commonHeight,
                    cutInUpper: upperHeight,
                    startInLower: lowerHeight
                )
            }
        }

        // Fixed header: equal rows from the top. Small gaps are allowed inside the
        // status bar (clock, battery), up to two noisy rows elsewhere.
        let fixedLimit = Int(Double(commonHeight) * 0.4)
        var topFixed = 0
        var gaps = 0
        for y in 0..<fixedLimit {
            if sameFromTop[y] {
                topFixed = y + 1
                gaps = 0
            } else if y < statusZone {
                continue
            } else {
                gaps += 1
                if gaps > 2 { break }
            }
        }

        var bottomFixed = 0
        gaps = 0
        for index in 0..<fixedLimit {
            if sameFromBottom[index] {
                bottomFixed = index + 1
                gaps = 0
            } else {
                gaps += 1
                if gaps > 2 { break }
            }
        }

        if topFixed + bottomFixed > Int(Double(commonHeight) * 0.7) {
            topFixed = 0
            bottomFixed = 0
        }

        let upperContentBottom = upperHeight - bottomFixed
        let lowerContentBottom = lowerHeight - bottomFixed
        let contentHeight = min(upperContentBottom, lowerContentBottom) - topFixed

        let unmatched = FramePairAnalysis(
            isDuplicate: false,
            isMatched: false,
            offset: 0,
            topFixedHeight: topFixed,
            bottomFixedHeight: bottomFixed,
            contentHeight: max(0, contentHeight),
            cutInUpper: max(1, upperContentBottom),
            startInLower: min(topFixed, lowerHeight - 1)
        )

        guard contentHeight >= 16 else {
            return unmatched
        }

        let minimumOverlap = max(4, Int(Double(contentHeight) * 0.03))
        let minimumOffset = max(1, contentHeight - Int(Double(contentHeight) * maximumOverlapFraction))
        let maximumOffset = upperContentBottom - topFixed - minimumOverlap
        guard maximumOffset >= minimumOffset else {
            return unmatched
        }

        let texturedRows = (topFixed..<lowerContentBottom).filter { textured[$0] }
        guard !texturedRows.isEmpty else {
            return unmatched
        }

        // Coarse search: count textured rows of the lower frame that reappear in the
        // upper frame at each candidate offset.
        var counts = [Int](repeating: 0, count: maximumOffset + 1)
        for offset in minimumOffset...maximumOffset {
            let limit = min(lowerContentBottom, upperContentBottom - offset)
            var count = 0
            for y in texturedRows {
                if y >= limit { break }
                if rowsEqual(upper.coarse, (y + offset) * upper.coarseBins, lower.coarse, y * lower.coarseBins, coarseBins) {
                    count += 1
                }
            }
            counts[offset] = count
        }

        let ranked = (minimumOffset...maximumOffset)
            .filter { counts[$0] > 0 }
            .sorted { counts[$0] == counts[$1] ? $0 < $1 : counts[$0] > counts[$1] }
        var candidates: [Int] = []
        for offset in ranked {
            if candidates.allSatisfy({ abs($0 - offset) > 2 }) {
                candidates.append(offset)
                if candidates.count >= 6 { break }
            }
        }
        guard !candidates.isEmpty else {
            return unmatched
        }

        // Fine search around each candidate with full-resolution signatures.
        struct Score {
            let offset: Int
            let matched: Int
            let total: Int
            let difference: Float
        }

        func fineScore(_ offset: Int) -> Score {
            let limit = min(lowerContentBottom, upperContentBottom - offset)
            var matched = 0
            var total = 0
            var difference: Float = 0
            for y in texturedRows {
                if y >= limit { break }
                total += 1
                let upperBase = (y + offset) * upper.fineBins
                let lowerBase = y * lower.fineBins
                if rowsEqual(upper.fine, upperBase, lower.fine, lowerBase, bins) {
                    matched += 1
                    difference += meanDifference(upper.fine, upperBase, lower.fine, lowerBase, bins)
                }
            }
            return Score(offset: offset, matched: matched, total: total, difference: difference)
        }

        var scores: [Score] = []
        var evaluated = Set<Int>()
        for candidate in candidates {
            for offset in max(minimumOffset, candidate - 2)...min(maximumOffset, candidate + 2)
            where !evaluated.contains(offset) {
                evaluated.insert(offset)
                scores.append(fineScore(offset))
            }
        }

        scores.sort { left, right in
            if left.matched != right.matched { return left.matched > right.matched }
            if left.difference != right.difference { return left.difference < right.difference }
            return left.offset < right.offset
        }

        guard let best = scores.first, best.matched > 0 else {
            return unmatched
        }

        let separation = max(4, contentHeight / 100)
        let second = scores
            .filter { abs($0.offset - best.offset) > separation }
            .map(\.matched)
            .max() ?? 0
        let ratio = Double(best.matched) / Double(max(1, best.total))
        let distinct = Double(second) * 1.5 <= Double(best.matched) || ratio >= 0.7
        guard best.matched >= 3, ratio >= 0.25, distinct else {
            return unmatched
        }

        // Seam: middle of the longest run of equal rows inside the overlap, which
        // keeps it away from blurred bars and other changing regions.
        let offset = best.offset
        let overlapEnd = min(lowerContentBottom, upperContentBottom - offset)
        var bestRunStart = topFixed
        var bestRunLength = 0
        var runStart = topFixed
        var runLength = 0
        for y in topFixed..<max(topFixed, overlapEnd) {
            if fineEqual(y + offset, y) {
                if runLength == 0 { runStart = y }
                runLength += 1
                if runLength > bestRunLength {
                    bestRunLength = runLength
                    bestRunStart = runStart
                }
            } else {
                runLength = 0
            }
        }

        let seamInLower = bestRunLength > 0
            ? bestRunStart + bestRunLength / 2
            : (topFixed + overlapEnd) / 2

        return FramePairAnalysis(
            isDuplicate: false,
            isMatched: true,
            offset: offset,
            topFixedHeight: topFixed,
            bottomFixedHeight: bottomFixed,
            contentHeight: contentHeight,
            cutInUpper: seamInLower + offset,
            startInLower: seamInLower
        )
    }

    private func rowsEqual(_ left: [Float], _ leftBase: Int, _ right: [Float], _ rightBase: Int, _ count: Int) -> Bool {
        let maximumBinDifference = tolerance * 4
        let maximumTotal = tolerance / 2 * Float(count)
        return left.withUnsafeBufferPointer { leftBuffer -> Bool in
            right.withUnsafeBufferPointer { rightBuffer -> Bool in
                var total: Float = 0
                for index in 0..<count {
                    let difference = abs(leftBuffer[leftBase + index] - rightBuffer[rightBase + index])
                    if difference > maximumBinDifference { return false }
                    total += difference
                }
                return total <= maximumTotal
            }
        }
    }

    private func meanDifference(_ left: [Float], _ leftBase: Int, _ right: [Float], _ rightBase: Int, _ count: Int) -> Float {
        var total: Float = 0
        for index in 0..<count {
            total += abs(left[leftBase + index] - right[rightBase + index])
        }
        return total / Float(max(1, count))
    }
}
