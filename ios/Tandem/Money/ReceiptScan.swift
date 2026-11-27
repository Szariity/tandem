import SwiftUI
import Vision
import UIKit

/// Camera sheet for receipt photos (falls back to library where there's no camera).
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// On-device Vision OCR → (merchant, total, date). The result only *prefills*
/// the form — the user always reviews before saving.
struct ReceiptScan {
    var payee: String? = nil
    var amountMinor: Int64? = nil
    var date: Date? = nil

    static func read(_ image: UIImage, completion: @escaping (ReceiptScan) -> Void) {
        guard let cg = image.cgImage else { completion(ReceiptScan()); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let req = VNRecognizeTextRequest { req, _ in
                let lines = (req.results as? [VNRecognizedTextObservation] ?? [])
                    .compactMap { $0.topCandidates(1).first?.string }
                completion(parse(lines))
            }
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
        }
    }

    private static let moneyRe = try! NSRegularExpression(
        pattern: #"R?\s?(\d[\d ]*[.,]\d{2})"#)
    private static let totalRe = try! NSRegularExpression(
        pattern: #"(?i)total|amount\s*due|to\s*pay|balance\s*due|due"#)
    // payment-breakdown lines are never the total itself
    private static let skipRe = try! NSRegularExpression(
        pattern: #"(?i)subtotal|change|tender|cash|visa|mastercard|eft|rounding|discount|loyalty|points|vat|tax"#)
    private static let dateRe = try! NSRegularExpression(
        pattern: #"\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b"#)

    private static func parse(_ lines: [String]) -> ReceiptScan {
        var out = ReceiptScan()
        var best = 0.0, keywordHit = 0.0
        for l in lines {
            let range = NSRange(l.startIndex..., in: l)

            // merchant = first line that's mostly letters (skip invoice/date rows)
            if out.payee == nil,
               l.range(of: #"[A-Za-z]{3,}"#, options: .regularExpression) != nil,
               l.range(of: #"\d{2}[/:\-. ]\d{2}"#, options: .regularExpression) == nil,
               !l.lowercased().contains("tax"), !l.lowercased().contains("invoice"),
               !l.lowercased().contains("vat") {
                out.payee = l.trimmingCharacters(in: .whitespaces)
            }

            let isTotalLine = totalRe.firstMatch(in: l, range: range) != nil
            let skip = skipRe.firstMatch(in: l, range: range) != nil && !isTotalLine
            for m in moneyRe.matches(in: l, range: range) {
                guard let r = Range(m.range(at: 1), in: l) else { continue }
                let s = l[r].replacingOccurrences(of: " ", with: "")
                    .replacingOccurrences(of: ",", with: ".")
                guard let v = Double(s) else { continue }
                if isTotalLine { keywordHit = max(keywordHit, v) }
                else if !skip { best = max(best, v) }
            }

            if out.date == nil,
               let m = dateRe.firstMatch(in: l, range: range),
               let r = Range(m.range, in: l) {
                out.date = parseDate(String(l[r]))
            }
        }
        let total = keywordHit > 0 ? keywordHit : best
        if total > 0 { out.amountMinor = Int64((total * 100).rounded()) }
        return out
    }

    private static func parseDate(_ s: String) -> Date? {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_ZA")
        for f in ["dd/MM/yyyy", "dd-MM-yyyy", "dd.MM.yyyy", "yyyy/MM/dd",
                  "yyyy-MM-dd", "dd/MM/yy", "dd-MM-yy", "dd.MM.yy"] {
            df.dateFormat = f
            if let d = df.date(from: s) { return d }
        }
        return nil
    }
}
