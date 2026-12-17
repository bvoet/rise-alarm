import UIKit
import Vision

enum PhotoStore {
    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Photos", isDirectory: true)
    }

    static func url(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).jpg") }

    static func save(_ image: UIImage, for id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let small = PhotoMatcher.normalized(image, maxSide: 1024)
        guard let data = small.jpegData(compressionQuality: 0.85) else { return }
        try data.write(to: url(for: id))
    }

    static func load(for id: UUID) -> UIImage? { UIImage(contentsOfFile: url(for: id).path) }

    static func delete(for id: UUID) { try? FileManager.default.removeItem(at: url(for: id)) }
}

enum PhotoMatcher {
    struct Result {
        let distance: Float
        let threshold: Float
        var isMatch: Bool { distance <= threshold }
        /// 0...100, purely for showing the user how close they were.
        var similarity: Int { max(0, min(100, Int((1 - distance / (threshold * 2)) * 100))) }
    }

    /// Lower distance = more similar. Strict alarms need a closer match.
    static func threshold(strictness: Double) -> Float {
        Float(0.95 - 0.5 * strictness)
    }

    static func compare(_ photo: UIImage, to reference: UIImage, strictness: Double) async throws -> Result {
        try await Task.detached(priority: .userInitiated) {
            let a = try Self.featurePrint(Self.normalized(photo, maxSide: 512))
            let b = try Self.featurePrint(Self.normalized(reference, maxSide: 512))
            var distance: Float = 0
            try a.computeDistance(&distance, to: b)
            return Result(distance: distance, threshold: Self.threshold(strictness: strictness))
        }.value
    }

    private static func featurePrint(_ image: UIImage) throws -> VNFeaturePrintObservation {
        guard let cg = image.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNGenerateImageFeaturePrintRequest()
        try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        guard let result = request.results?.first else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }

    /// Redraws upright and smaller, so camera rotation doesn't affect the match.
    static func normalized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
