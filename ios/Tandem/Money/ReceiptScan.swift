import SwiftUI
import Vision
import VisionKit
import UIKit

/// Apple's document scanner — detects the slip's edges and snaps it on its own,
/// no shutter press. Review strip + Save still appear (that part is Apple's UI).
struct ReceiptScanner: UIViewControllerRepresentable {
    var onImages: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss

    static var supported: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: ReceiptScanner
        init(_ p: ReceiptScanner) { parent = p }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            parent.onImages((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
            parent.dismiss()
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) { parent.dismiss() }
    }
}

/// Camera sheet for receipt photos — fallback for devices without the document scanner.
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

    var confidence = 0   // 0 nothing · 1 has an amount · 2 amount on a "total" line

    /// OCR every scanned page; pick the page that actually found a total.
    /// Vision callbacks hit arbitrary queues — serialize bookkeeping, finish on main.
    static func readBest(_ images: [UIImage], completion: @escaping (ReceiptScan) -> Void) {
        guard !images.isEmpty else { completion(ReceiptScan()); return }
        let q = DispatchQueue(label: "td.receiptscan.collect")
        var results: [ReceiptScan?] = Array(repeating: nil, count: images.count)
        var left = images.count
        for (i, img) in images.enumerated() {
            read(img) { r in
                var done: [ReceiptScan]? = nil
                q.sync {
                    results[i] = r; left -= 1
                    if left == 0 { done = results.compactMap { $0 } }
                }
                if let done {
                    let best = done.max {
                        ($0.confidence, $0.amountMinor ?? 0) < ($1.confidence, $1.amountMinor ?? 0)
                    } ?? ReceiptScan()
                    DispatchQueue.main.async { completion(best) }
                }
            }
        }
    }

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

    // digits + any separators ending in ".NN" — handles "$2,504.13", "R1 234,56",
    // "850.00". Value = all digits with last two as decimals, so separators
    // (space, comma, period, apostrophe, NBSP) can never mangle the number.
    private static let moneyRe = try! NSRegularExpression(
        pattern: #"(\d[\d\x{00A0} .,']*[.,]\d{2})"#)
    private static let totalRe = try! NSRegularExpression(
        pattern: #"(?i)\btotal\b|amount\s*due|to\s*pay|balance\s*due|grand\s*amount"#)
    // payment/breakdown lines are never the total itself — "subtotal" and "tax"
    // both contain "total"/amounts but must lose to the real Total line
    private static let skipRe = try! NSRegularExpression(
        pattern: #"(?i)subtotal|change|tender|\bcash\b|visa|master|amex|eft|rounding|discount|loyalty|points|vat|tax|tip\b|paid|card\b|auth|approval|ref\b"#)
    private static let dateRe = try! NSRegularExpression(
        pattern: #"\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b"#)
    // "13 Dec 2024" / "Dec 13, 2024" / "13 December 24" — receipts print
    // month names as often as numeric dates.
    private static let monthNameRe = try! NSRegularExpression(
        pattern: #"(?i)\b(?:([0-3]?\d)(?:st|nd|rd|th)?\s+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)|(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+([0-3]?\d)(?:st|nd|rd|th)?)\s*,?\s*(\d{2,4})\b"#)

    /// digits-only → /100 decimal (last two digits are cents)
    private static func amountValue(_ s: Substring) -> Double? {
        let digits = s.filter(\.isNumber)
        guard digits.count >= 3, let v = Double(String(digits)) else { return nil }
        return v / 100
    }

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
                guard let r = Range(m.range(at: 1), in: l),
                      let v = amountValue(l[r]) else { continue }
                if isTotalLine { keywordHit = max(keywordHit, v) }
                else if !skip { best = max(best, v) }
            }

            if out.date == nil,
               let m = dateRe.firstMatch(in: l, range: range),
               let r = Range(m.range, in: l) {
                out.date = parseDate(String(l[r]))
            }
            if out.date == nil,
               let m = monthNameRe.firstMatch(in: l, range: range) {
                func grp(_ n: Int) -> String? {
                    Range(m.range(at: n), in: l).map { String(l[$0]) }
                }
                // groups 1+2 = "13 Dec", groups 3+4 = "Dec 13", group 5 = year
                if let y = grp(5),
                   let dayS = grp(1) ?? grp(4), let monS = grp(2) ?? grp(3),
                   let day = Int(dayS), let year = Int(y),
                   let mo = Self.monthNumber(monS) {
                    var c = DateComponents(); c.day = day; c.month = mo
                    c.year = year < 100 ? 2000 + year : year
                    out.date = Calendar.current.date(from: c)
                }
            }
        }
        if keywordHit > 0 {
            out.amountMinor = Int64((keywordHit * 100).rounded())
            out.confidence = 2
        } else if best > 0 {
            out.amountMinor = Int64((best * 100).rounded())
            out.confidence = 1
        }
        return out
    }

    private static func monthNumber(_ s: String) -> Int? {
        switch String(s.prefix(3)).lowercased() {
        case "jan": return 1; case "feb": return 2; case "mar": return 3
        case "apr": return 4; case "may": return 5; case "jun": return 6
        case "jul": return 7; case "aug": return 8; case "sep": return 9
        case "oct": return 10; case "nov": return 11; case "dec": return 12
        default: return nil
        }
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
