import Foundation
import UniformTypeIdentifiers
import WebKit

final class LocalSiteHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "leor"
    static let host = "app"

    private let root: URL
    private let lock = NSLock()
    private var stopped = Set<ObjectIdentifier>()

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let taskID = ObjectIdentifier(urlSchemeTask)
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        do {
            let fileURL = try resolvedFileURL(for: url)
            let data = try Data(contentsOf: fileURL)
            let mime = mimeType(for: fileURL)
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: [
                    "Content-Type": contentType(mime),
                    "Content-Length": "\(data.count)",
                    "Access-Control-Allow-Origin": "*",
                    "Cache-Control": "no-cache"
                ]
            ) else {
                throw URLError(.badServerResponse)
            }
            guard !isStopped(taskID) else { return }
            urlSchemeTask.didReceive(response)
            guard !isStopped(taskID) else { return }
            urlSchemeTask.didReceive(data)
            guard !isStopped(taskID) else { return }
            urlSchemeTask.didFinish()
        } catch {
            guard !isStopped(taskID) else { return }
            if let response = HTTPURLResponse(
                url: url,
                statusCode: 404,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/plain; charset=utf-8"]
            ) {
                urlSchemeTask.didReceive(response)
                urlSchemeTask.didReceive(Data("Not found".utf8))
                urlSchemeTask.didFinish()
            } else {
                urlSchemeTask.didFailWithError(error)
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        lock.lock()
        stopped.insert(ObjectIdentifier(urlSchemeTask))
        lock.unlock()
    }

    private func isStopped(_ id: ObjectIdentifier) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped.contains(id)
    }

    private func resolvedFileURL(for url: URL) throws -> URL {
        var path = url.path
        if path.isEmpty || path == "/" {
            path = "/index.html"
        }
        if path.hasSuffix("/") {
            path += "index.html"
        }

        let relative = String(path.drop(while: { $0 == "/" }))
        let candidate = root.appendingPathComponent(relative).standardizedFileURL
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard candidate.path == root.path || candidate.path.hasPrefix(rootPath) else {
            throw URLError(.noPermissionsToReadFile)
        }
        guard FileManager.default.fileExists(atPath: candidate.path) else {
            throw URLError(.fileDoesNotExist)
        }
        return candidate
    }

    private func mimeType(for fileURL: URL) -> String {
        switch fileURL.pathExtension.lowercased() {
        case "html", "htm":
            return "text/html"
        case "js":
            return "text/javascript"
        case "css":
            return "text/css"
        case "json":
            return "application/json"
        case "b64", "txt":
            return "text/plain"
        case "png":
            return "image/png"
        case "jpg", "jpeg":
            return "image/jpeg"
        case "gif":
            return "image/gif"
        case "svg":
            return "image/svg+xml"
        case "webp":
            return "image/webp"
        default:
            if let type = UTType(filenameExtension: fileURL.pathExtension),
               let mime = type.preferredMIMEType {
                return mime
            }
            return "application/octet-stream"
        }
    }

    private func contentType(_ mime: String) -> String {
        if mime.hasPrefix("text/") || mime == "application/json" || mime == "image/svg+xml" {
            return mime + "; charset=utf-8"
        }
        return mime
    }
}
