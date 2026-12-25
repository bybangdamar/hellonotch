import AppKit
import Foundation
import Vision

enum ClipboardOCRService {
    enum ExtractionResult: Sendable {
        case barcode(String)
        case text(String)
        case none
    }

    /// Performs offline, on-device QR/barcode detection and OCR on a background queue using Apple's Vision framework.
    /// Zero network calls, zero new system permissions.
    static func extractContent(from image: NSImage, completion: @escaping (ExtractionResult) -> Void) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            DispatchQueue.main.async {
                completion(.none)
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

            // 1. Check QR codes & barcodes first (fast & exact)
            let barcodeRequest = VNDetectBarcodesRequest()
            do {
                try handler.perform([barcodeRequest])
                var seen = Set<String>()
                let payloads = (barcodeRequest.results ?? []).compactMap { observation -> String? in
                    guard let value = observation.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !value.isEmpty,
                          !seen.contains(value) else { return nil }
                    seen.insert(value)
                    return value
                }
                if !payloads.isEmpty {
                    let combined = payloads.joined(separator: "\n")
                    DispatchQueue.main.async {
                        completion(.barcode(combined))
                    }
                    return
                }
            } catch {
                // Fall through to text OCR
            }

            // 2. Fallback to text recognition (OCR)
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = .accurate
            textRequest.usesLanguageCorrection = true

            do {
                try handler.perform([textRequest])
                let lines = (textRequest.results ?? []).compactMap { observation in
                    observation.topCandidates(1).first?.string
                }
                let combined = lines
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                DispatchQueue.main.async {
                    completion(combined.isEmpty ? .none : .text(combined))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.none)
                }
            }
        }
    }

    static func extractText(from image: NSImage, completion: @escaping (String?) -> Void) {
        extractContent(from: image) { result in
            switch result {
            case .barcode(let value), .text(let value):
                completion(value)
            case .none:
                completion(nil)
            }
        }
    }
}
