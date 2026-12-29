import Foundation
import Vision

enum ScreenRecognition: Equatable {
    case qr([String])
    case text(String)

    var content: String {
        switch self {
        case .qr(let codes): return codes.joined(separator: "\n")
        case .text(let text): return text
        }
    }

    static func read(_ image: Data) throws -> ScreenRecognition? {
        let handler = VNImageRequestHandler(data: image, options: [:])
        let barcodes = VNDetectBarcodesRequest()
        barcodes.symbologies = [.qr]
        try handler.perform([barcodes])

        // Prefer the exact payload over OCR of the pattern or a nearby caption.
        var codes: [String] = []
        for observation in barcodes.results ?? [] {
            if let value = observation.payloadStringValue, !value.isEmpty, !codes.contains(value) {
                codes.append(value)
            }
        }
        if !codes.isEmpty { return .qr(codes) }

        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.automaticallyDetectsLanguage = true
        text.minimumTextHeight = 0
        try handler.perform([text])
        let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let result = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : .text(result)
    }
}
