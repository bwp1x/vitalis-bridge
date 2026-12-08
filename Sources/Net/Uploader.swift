import Foundation

struct Sample: Codable, Equatable {
    let kind: SampleKind
    let value: Double
    let ts: Int

    init(kind: SampleKind, value: Double, date: Date) {
        self.kind = kind
        self.value = value
        self.ts = Int(date.timeIntervalSince1970 * 1000)
    }
}

struct IngestPayload: Codable {
    let battery: Int?
    let firmware: String?
    let samples: [Sample]
}

enum UploadError: LocalizedError {
    case invalidServer
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidServer:
            return "Endereço do servidor inválido."
        case .server(let message):
            return message
        }
    }
}

struct Uploader {
    func ingest(server: String, token: String, battery: Int?, firmware: String?, samples: [Sample]) async throws {
        let trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let base = URL(string: trimmed.hasPrefix("http") ? trimmed : "https://\(trimmed)") else {
            throw UploadError.invalidServer
        }
        let url = base.appendingPathComponent("api/ingest")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(IngestPayload(battery: battery, firmware: firmware, samples: samples))

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UploadError.server("Sem resposta do servidor.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw UploadError.server("Servidor respondeu \(http.statusCode): \(message)")
        }
    }
}
