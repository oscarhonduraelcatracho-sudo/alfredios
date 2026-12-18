import Foundation

private struct PatchListResponse: Decodable {
    let patches: [PatchRecord]
}

private struct KeyListResponse: Decodable {
    let keys: [AccessKeyRecord]
}

private struct AccessKeyResponse: Decodable {
    let key: AccessKeyRecord
}

struct PatchRecord: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let description: String
    let category: String
    let route: String
    let original_filename: String
    let content_type: String?
    let size_bytes: Int64
    let sha256: String?
    let version: Int
    let enabled: Bool?
    let created_at: String?
    let updated_at: String?
}

struct KeyValidationResult: Codable {
    let valid: Bool
    let label: String?
    let expires_at: String?
    let error: String?
}

struct AccessKeyRecord: Identifiable, Codable {
    let id: String
    let key: String?
    let key_preview: String?
    let label: String?
    let expires_at: String?
    let revoked: Bool
    let created_at: String?
}

enum PatchAPIError: Error, LocalizedError {
    case server(String)
    case badURL
    case decoding

    var errorDescription: String? {
        switch self {
        case .server(let msg): return msg
        case .badURL: return "URL inválida"
        case .decoding: return "Respuesta del servidor no válida"
        }
    }
}

final class PatchAPI {
    static let shared = PatchAPI()

    /// Base URL del backend de patches en Railway.
    /// Cámbiala si usas otro dominio.
    var baseURL: URL {
        let saved = UserDefaults.standard.string(forKey: "patch.api.url")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let environment = ProcessInfo.processInfo.environment["PATCH_API_URL"]
        let candidates = [saved, environment].compactMap { $0 }.filter { !$0.isEmpty }
        for candidate in candidates {
            guard let url = URL(string: candidate),
                  let scheme = url.scheme?.lowercased(),
                  ["https", "http"].contains(scheme),
                  url.host != nil else { continue }
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let path = components?.path, !path.hasSuffix("/") {
                components?.path = path + "/"
            }
            return components?.url ?? url
        }
        // Dominio de respaldo; puede reemplazarse desde la pantalla de acceso.
        return URL(string: "https://alfredios-production.up.railway.app")!
    }

    private func request(
        path: String,
        method: String = "GET",
        key: String? = nil,
        token: String? = nil,
        body: Data? = nil,
        contentType: String? = "application/json"
    ) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: path, relativeTo: baseURL) else { throw PatchAPIError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 60
        if let key, !key.isEmpty {
            req.setValue(key, forHTTPHeaderField: "X-Access-Key")
        }
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let contentType {
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        req.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw PatchAPIError.server("Sin respuesta HTTP")
        }
        if !(200..<300).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw PatchAPIError.server(msg)
        }
        return (data, http)
    }

    // MARK: - Cliente

    func validateKey(_ key: String) async throws -> KeyValidationResult {
        let body = try JSONEncoder().encode(["key": key])
        let (data, _) = try await request(path: "v1/keys/validate", method: "POST", body: body)
        return try JSONDecoder().decode(KeyValidationResult.self, from: data)
    }

    func catalog(key: String) async throws -> [PatchRecord] {
        let (data, _) = try await request(path: "v1/patches", key: key)
        return try JSONDecoder().decode(PatchListResponse.self, from: data).patches
    }

    func downloadURL(id: String, key: String) async throws -> URL {
        let (data, _) = try await request(path: "v1/patches/\(id)/download", key: key)
        struct DL: Codable { let url: String }
        let parsed = try JSONDecoder().decode(DL.self, from: data)
        guard let url = URL(string: parsed.url) else { throw PatchAPIError.badURL }
        return url
    }

    // MARK: - Admin

    func adminCatalog(token: String) async throws -> [PatchRecord] {
        let (data, _) = try await request(path: "v1/admin/patches", token: token)
        return try JSONDecoder().decode(PatchListResponse.self, from: data).patches
    }

    func adminKeys(token: String) async throws -> [AccessKeyRecord] {
        let (data, _) = try await request(path: "v1/admin/keys", token: token)
        return try JSONDecoder().decode(KeyListResponse.self, from: data).keys
    }

    func upload(
        name: String,
        description: String,
        category: String,
        route: String,
        fileURL: URL,
        token: String
    ) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        func field(_ name: String, _ value: String) {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }
        field("name", name)
        field("description", description)
        field("category", category)
        field("route", route)
        let fileData = try Self.readCoordinatedFile(at: fileURL)
        let filename = fileURL.lastPathComponent
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: application/octet-stream\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")
        _ = try await request(
            path: "v1/admin/patches",
            method: "POST",
            token: token,
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
    }

    func updatePatch(
        id: String,
        name: String,
        description: String,
        category: String,
        route: String,
        token: String
    ) async throws {
        let payload: [String: Any] = [
            "name": name,
            "description": description,
            "category": category,
            "route": route
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await request(path: "v1/admin/patches/\(id)", method: "PATCH", token: token, body: body)
    }

    func replacePatchFile(id: String, fileURL: URL, token: String) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        let fileData = try Self.readCoordinatedFile(at: fileURL)
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileURL.lastPathComponent)\"\r\n")
        append("Content-Type: application/octet-stream\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")
        _ = try await request(
            path: "v1/admin/patches/\(id)/file",
            method: "PUT",
            token: token,
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
    }

    private static func readCoordinatedFile(at url: URL) throws -> Data {
        var coordinationError: NSError?
        var readError: Error?
        var result = Data()
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            do { result = try Data(contentsOf: coordinatedURL, options: .mappedIfSafe) }
            catch { readError = error }
        }
        if let coordinationError { throw coordinationError }
        if let readError { throw readError }
        return result
    }

    func setEnabled(id: String, enabled: Bool, token: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["enabled": enabled])
        _ = try await request(path: "v1/admin/patches/\(id)", method: "PATCH", token: token, body: body)
    }

    func delete(id: String, token: String) async throws {
        _ = try await request(path: "v1/admin/patches/\(id)", method: "DELETE", token: token)
    }

    func createKey(label: String, days: Int?, hours: Int?, token: String) async throws -> AccessKeyRecord {
        var payload: [String: Any] = ["label": label]
        if let hours, hours > 0 { payload["hours"] = hours }
        else { payload["days"] = days ?? 30 }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let (data, _) = try await request(path: "v1/admin/keys", method: "POST", token: token, body: body)
        return try JSONDecoder().decode(AccessKeyResponse.self, from: data).key
    }

    func resetKey(id: String, token: String) async throws -> AccessKeyRecord {
        let (data, _) = try await request(path: "v1/admin/keys/\(id)/reset", method: "POST", token: token)
        return try JSONDecoder().decode(AccessKeyResponse.self, from: data).key
    }

    func setKeyRevoked(id: String, revoked: Bool, token: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["revoked": revoked])
        _ = try await request(path: "v1/admin/keys/\(id)", method: "PATCH", token: token, body: body)
    }

    func deleteKey(id: String, token: String) async throws {
        _ = try await request(path: "v1/admin/keys/\(id)", method: "DELETE", token: token)
    }
}
