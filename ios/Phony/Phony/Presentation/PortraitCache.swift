import Foundation

actor PortraitCache {
    static let shared = PortraitCache(
        directory: URL.cachesDirectory.appending(path: "Portraits", directoryHint: .isDirectory)
    )

    let directory: URL
    private let session: URLSession
    private var memory: [URL: Data] = [:]

    init(directory: URL, session: URLSession = .shared) {
        self.directory = directory
        self.session = session
    }

    nonisolated static func fileName(for url: URL) -> String {
        let name = url.lastPathComponent
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let safe = String(String.UnicodeScalarView(name.unicodeScalars.filter { allowed.contains($0) }))
        return safe.isEmpty || safe.hasPrefix(".") ? "portrait-\(ScoreColour.digest(url.absoluteString))" : safe
    }

    func cachedData(for url: URL) -> Data? {
        if let data = memory[url] {
            return data
        }
        guard let data = try? Data(contentsOf: directory.appending(path: Self.fileName(for: url))), !data.isEmpty
        else { return nil }
        memory[url] = data
        return data
    }

    func data(for url: URL) async -> Data? {
        if let cached = cachedData(for: url) {
            return cached
        }
        guard let (data, response) = try? await session.data(from: url),
            let http = response as? HTTPURLResponse, http.statusCode == 200,
            http.mimeType?.hasPrefix("image/") == true, !data.isEmpty
        else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: directory.appending(path: Self.fileName(for: url)), options: .atomic)
        memory[url] = data
        return data
    }
}
