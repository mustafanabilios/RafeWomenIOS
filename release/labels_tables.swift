// Tries Apple's document reader (iOS 26, macOS 26) on the same label photos: which tables it
// finds and what is in their cells. One JSON object per photo.

import Foundation
import Vision

@main
struct Tables {
    static func main() async throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter({ $0.pathExtension == "jpg" }).sorted(by: { $0.path < $1.path }) {
            var request = RecognizeDocumentsRequest()
            request.textRecognitionOptions.automaticallyDetectLanguage = true
            request.textRecognitionOptions.useLanguageCorrection = false
            let start = Date()
            var said: [String: Any] = ["code": file.deletingPathExtension().lastPathComponent]
            do {
                let seen = try await request.perform(on: file)
                let tables = seen.flatMap { $0.document.tables }
                said["tables"] = tables.map { table in table.rows.map { row in row.map { $0.content.text.transcript } } }
            } catch { said["error"] = "\(error)" }
            said["s"] = (Date().timeIntervalSince(start) * 100).rounded() / 100
            let data = try JSONSerialization.data(withJSONObject: said, options: [.withoutEscapingSlashes])
            print(String(decoding: data, as: UTF8.self))
        }
    }
}
