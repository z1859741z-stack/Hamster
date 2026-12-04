import PhotosUI
import ScrollStitchCore
import SwiftUI

@MainActor
final class StitchWorkspace: ObservableObject {
    enum ImportMode: String, CaseIterable, Identifiable {
        case screenshots
        case recording

        var id: String { rawValue }

        var symbolName: String {
            switch self {
            case .screenshots: "photo.stack"
            case .recording: "record.circle"
            }
        }
    }

    enum StatusMessage: Equatable {
        case loadingScreenshots(Int)
        case loadedScreenshots(Int)
        case chooseAtLeastTwoScreenshots
        case loadingRecording
        case couldNotLoadRecording
        case recordingReady
        case chooseRecordingFirst
        case longScreenshotReady
        case longScreenshotReadyWithWarnings(unmatchedSeams: [Int], droppedDuplicates: Int, truncatedAtHeight: Int?)
        case savedToPhotos
        case custom(String)
    }

    enum ProcessingState {
        case idle
        case loading(StatusMessage)
        case stitching
        case saving
        case success(StatusMessage)
        case failure(StatusMessage)

        var isBusy: Bool {
            switch self {
            case .loading, .stitching, .saving: true
            case .idle, .success, .failure: false
            }
        }

        var symbolName: String {
            switch self {
            case .idle: "checkmark.circle"
            case .loading, .stitching, .saving: "hourglass"
            case .success: "checkmark.circle.fill"
            case .failure: "exclamationmark.triangle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .failure: .red
            case .success(.longScreenshotReadyWithWarnings(_, _, _)): .orange
            case .success: .green
            default: .secondary
            }
        }
    }

    @Published var mode: ImportMode = .screenshots
    @Published var selectedImages: [UIImage] = []
    @Published var selectedVideoURL: URL?
    @Published var selectedVideoName: String?
    @Published var resultImage: UIImage? {
        didSet { previewImage = resultImage.map(Self.makePreview) }
    }
    /// Downscaled copy for on-screen preview, so very long images stay cheap to display.
    @Published private(set) var previewImage: UIImage?
    @Published var stitchPlan: StitchPlan?
    @Published var sourceFrameCount = 0
    @Published var keptFrameCount = 0
    @Published var topCrop: Double = 0
    @Published var bottomCrop: Double = 0
    @Published var state: ProcessingState = .idle

    @Published var matchTolerance: Double = 4
    @Published var frameInterval: Double = 0.3
    @Published var maximumFrameCount: Double = 120

    private var droppedDuplicateCount = 0

    private let processingOperation: StitchProcessingOperation

    init(processingOperation: @escaping StitchProcessingOperation = StitchProcessingPipeline.process) {
        self.processingOperation = processingOperation
    }

    var canStitch: Bool {
        switch mode {
        case .screenshots:
            selectedImages.count >= 2
        case .recording:
            selectedVideoURL != nil
        }
    }

    func loadImages(from items: [PhotosPickerItem]) async {
        resetStitchResult()

        guard !items.isEmpty else {
            selectedImages = []
            state = .idle
            return
        }

        selectedImages = []
        state = .loading(.loadingScreenshots(items.count))

        do {
            var images: [UIImage] = []
            for item in items {
                if let data = try await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    images.append(image.normalizedForStitching())
                }
            }

            selectedImages = images
            state = images.count >= 2
                ? .success(.loadedScreenshots(images.count))
                : .failure(.chooseAtLeastTwoScreenshots)
        } catch {
            state = .failure(.custom(error.localizedDescription))
        }
    }

    func loadVideo(from item: PhotosPickerItem?) async {
        resetStitchResult()

        guard let item else {
            selectedVideoURL = nil
            selectedVideoName = nil
            state = .idle
            return
        }

        selectedVideoURL = nil
        selectedVideoName = nil
        state = .loading(.loadingRecording)

        do {
            guard let movie = try await item.loadTransferable(type: ScreenRecordingMovie.self) else {
                state = .failure(.couldNotLoadRecording)
                return
            }

            selectedVideoURL = movie.url
            selectedVideoName = movie.url.lastPathComponent
            state = .success(.recordingReady)
        } catch {
            state = .failure(.custom(error.localizedDescription))
        }
    }

    func stitch() async {
        resetStitchResult()
        state = .stitching

        do {
            let source: StitchProcessingRequest.Source
            switch mode {
            case .screenshots:
                source = .screenshots(selectedImages)
            case .recording:
                guard let selectedVideoURL else {
                    state = .failure(.chooseRecordingFirst)
                    return
                }
                source = .recording(selectedVideoURL)
            }

            let request = StitchProcessingRequest(
                source: source,
                matchTolerance: matchTolerance,
                frameInterval: frameInterval,
                maximumFrameCount: maximumFrameCount
            )

            let operation = processingOperation
            let output = try await Task.detached(priority: .userInitiated) {
                try await operation(request)
            }.value

            stitchPlan = output.stitchPlan
            sourceFrameCount = output.sourceFrameCount
            keptFrameCount = output.keptFrameCount
            topCrop = Double(output.stitchPlan.topCrop)
            bottomCrop = Double(output.stitchPlan.bottomCrop)
            droppedDuplicateCount = output.droppedDuplicateCount
            resultImage = output.resultImage
            state = .success(readyMessage(
                unmatched: output.unmatchedPairIndices,
                truncatedAt: output.isTruncated ? output.stitchPlan.maximumOutputHeight : nil
            ))
        } catch {
            state = .failure(.custom(error.localizedDescription))
        }
    }

    func updateCrop(top: Double, bottom: Double) {
        guard var plan = stitchPlan else { return }

        plan.topCrop = CGFloat(max(0, top))
        plan.bottomCrop = CGFloat(max(0, bottom))
        apply(plan)
    }

    func adjustSeam(pairIndex: Int, delta: Int) {
        guard var plan = stitchPlan,
              let index = plan.seams.firstIndex(where: { $0.pairIndex == pairIndex }) else {
            return
        }

        plan.seams[index].manualAdjustment += delta
        apply(plan)
    }

    func saveResult() async {
        guard let resultImage else { return }

        state = .saving

        do {
            try await PhotoLibraryWriter.save(resultImage)
            state = .success(.savedToPhotos)
        } catch {
            state = .failure(.custom(error.localizedDescription))
        }
    }

    func exportResultForSharing() -> ShareFile? {
        guard let resultImage,
              let data = resultImage.pngData() else {
            return nil
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScrollStitch-\(UUID().uuidString)")
            .appendingPathExtension("png")

        do {
            try data.write(to: url, options: [.atomic])
            return ShareFile(url: url)
        } catch {
            state = .failure(.custom(error.localizedDescription))
            return nil
        }
    }

    func exportResultAsPDFForSharing() -> ShareFile? {
        guard let resultImage else { return nil }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScrollStitch-\(UUID().uuidString)")
            .appendingPathExtension("pdf")

        do {
            try PDFLongImageExporter().export(image: resultImage, to: url)
            return ShareFile(url: url)
        } catch {
            state = .failure(.custom(error.localizedDescription))
            return nil
        }
    }

    private func apply(_ plan: StitchPlan) {
        do {
            let rendered = try plan.renderDetailed()
            stitchPlan = plan
            topCrop = Double(plan.topCrop)
            bottomCrop = Double(plan.bottomCrop)
            resultImage = rendered.image
            state = .success(readyMessage(
                unmatched: plan.unmatchedPairIndices,
                truncatedAt: rendered.isTruncated ? plan.maximumOutputHeight : nil
            ))
        } catch {
            state = .failure(.custom(error.localizedDescription))
        }
    }

    private func readyMessage(unmatched: [Int], truncatedAt: Int?) -> StatusMessage {
        if unmatched.isEmpty && droppedDuplicateCount == 0 && truncatedAt == nil {
            return .longScreenshotReady
        }
        return .longScreenshotReadyWithWarnings(
            unmatchedSeams: unmatched,
            droppedDuplicates: droppedDuplicateCount,
            truncatedAtHeight: truncatedAt
        )
    }

    private static func makePreview(_ image: UIImage) -> UIImage {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let factor = min(1, 900 / max(1, pixelWidth), 12_000 / max(1, pixelHeight))
        guard factor < 1 else { return image }

        let size = CGSize(
            width: max(1, (pixelWidth * factor).rounded()),
            height: max(1, (pixelHeight * factor).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func resetStitchResult() {
        droppedDuplicateCount = 0
        resultImage = nil
        stitchPlan = nil
        sourceFrameCount = 0
        keptFrameCount = 0
        topCrop = 0
        bottomCrop = 0
    }
}

private extension UIImage {
    func normalizedForStitching() -> UIImage {
        guard imageOrientation != .up else { return self }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
