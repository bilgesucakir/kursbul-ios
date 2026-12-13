import Foundation

public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

/// A request body, encoded when the request is built: JSON by default, multipart for file uploads.
public struct RequestBody: Sendable {
    let contentType: String
    let encode: @Sendable (JSONEncoder) throws -> Data

    public init<Value: Encodable & Sendable>(_ value: Value) {
        self.contentType = "application/json"
        self.encode = { encoder in try encoder.encode(value) }
    }

    private init(contentType: String, data: Data) {
        self.contentType = contentType
        self.encode = { _ in data }
    }

    /// One file as `multipart/form-data` (doc 25 images, doc 34 equipment upload).
    public static func multipart(field: String, file: UploadFile) -> RequestBody {
        let boundary = "kursbul-" + UUID().uuidString
        var data = Data()
        func line(_ text: String) { data.append(Data((text + "\r\n").utf8)) }
        line("--" + boundary)
        line("Content-Disposition: form-data; name=\"\(field)\"; filename=\"\(file.safeFileName)\"")
        line("Content-Type: " + file.mimeType)
        line("")
        data.append(file.data)
        line("")
        line("--" + boundary + "--")
        return RequestBody(contentType: "multipart/form-data; boundary=" + boundary, data: data)
    }
}

/// A file picked by the person, sent as one multipart part.
public struct UploadFile: Sendable, Equatable {
    public let data: Data
    public let fileName: String
    public let mimeType: String

    public init(data: Data, fileName: String, mimeType: String) {
        self.data = data
        self.fileName = fileName
        self.mimeType = mimeType
    }

    /// The name without quotes, line breaks or path parts, so it cannot break the part header.
    var safeFileName: String {
        let last = fileName.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? "file"
        let cleaned = last.filter { $0 != "\"" && $0 != "\r" && $0 != "\n" }
        return cleaned.isEmpty ? "file" : cleaned
    }
}

/// A file answer (Excel, CSV, PDF exports and templates, doc 24). The body is kept in memory;
/// the app writes it to a temporary file only to hand it to the share sheet.
public struct DownloadedFile: Decodable, Sendable, Equatable {
    public let data: Data
    public let fileName: String?
    public let contentType: String?

    public init(data: Data, fileName: String?, contentType: String?) {
        self.data = data
        self.fileName = fileName
        self.contentType = contentType
    }

    public init(from decoder: any Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "DownloadedFile is read from the raw body"))
    }

    /// The file name of a `Content-Disposition` header (`filename*=UTF-8''...` first, else `filename=`),
    /// without path parts.
    static func fileName(fromContentDisposition header: String?) -> String? {
        guard let header else { return nil }
        func value(after marker: String) -> String? {
            guard let range = header.range(of: marker) else { return nil }
            var text = String(header[range.upperBound...])
            if let end = text.firstIndex(of: ";") { text = String(text[..<end]) }
            return text.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        }
        var name: String
        if let extended = value(after: "filename*="), let quote = extended.range(of: "''") {
            name = String(extended[quote.upperBound...]).removingPercentEncoding ?? ""
        } else if let plain = value(after: "filename=") {
            name = plain
        } else {
            return nil
        }
        name = name.trimmingCharacters(in: .whitespaces)
        let last = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init)
        return (last?.isEmpty ?? true) ? nil : last
    }
}

public struct QueryItem: Sendable, Equatable {
    public let name: String
    public let value: String?

    public init(_ name: String, _ value: String?) {
        self.name = name
        self.value = value
    }
}

/// One API call: method, path under `/api/v1`, query, body and the answer type.
/// Path segments are kept apart and percent-encoded one by one, so an id can never change the route.
public struct Endpoint<Response: Decodable & Sendable>: Sendable {
    public let method: HTTPMethod
    public let path: [String]
    public let query: [QueryItem]
    public let body: RequestBody?
    /// Sends `Authorization: Bearer …` and refreshes on 401. False for the public auth endpoints.
    public let requiresAuth: Bool

    public init(
        _ method: HTTPMethod,
        _ path: [String],
        query: [QueryItem] = [],
        body: RequestBody? = nil,
        requiresAuth: Bool = true
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.requiresAuth = requiresAuth
    }
}

/// For 202 / 204 answers, or answers whose body the app does not need. The body is not read.
public struct EmptyResponse: Decodable, Sendable, Equatable {
    public init() {}
    public init(from decoder: any Decoder) throws {}
}

extension UUID {
    /// Lower case, as the API writes ids.
    var pathSegment: String { uuidString.lowercased() }
}
