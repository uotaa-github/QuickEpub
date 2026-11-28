import Foundation
import ZIPFoundation

public struct EPUBMetadata {
    public let author: String?
    public let cover: Data?

    public init(url: URL) {
        let publication = try? Publication(url: url)
        author = publication?.package.author ?? Self.authorFromFilename(url.deletingPathExtension().lastPathComponent)
        cover = publication?.cover
    }

    private static func authorFromFilename(_ name: String) -> String? {
        guard let start = name.firstIndex(of: "["),
              let end = name[start...].firstIndex(of: "]") else { return nil }
        return String(name[name.index(after: start)..<end]).nonBlank
    }
}

private struct Publication {
    enum ReadError: Error { case missingPackage, entryTooLarge }

    let archive: Archive
    let package: PackageParser
    let packagePath: String

    init(url: URL) throws {
        let archive = try Archive(url: url, accessMode: .read)
        guard let container = try Self.read("META-INF/container.xml", from: archive, limit: 128 * 1024),
              let packageReference = PackageParser.parse(container)?.rootfile,
              let packagePath = Self.resolve(packageReference),
              let data = try Self.read(packagePath, from: archive, limit: 4 * 1024 * 1024),
              let package = PackageParser.parse(data) else { throw ReadError.missingPackage }
        self.archive = archive
        self.packagePath = packagePath
        self.package = package
    }

    var cover: Data? {
        let primary = package.images.first { $0.properties.contains("cover-image") }
        let legacy = package.images.first { $0.id != nil && $0.id == package.legacyCoverID }
        for image in [primary, legacy].compactMap({ $0 }) {
            guard let path = Self.resolve(image.href, relativeTo: packagePath),
                  let data = try? Self.read(path, from: archive, limit: 24 * 1024 * 1024) else { continue }
            return data
        }
        guard let path = conventionalCoverPath else { return nil }
        return try? Self.read(path, from: archive, limit: 24 * 1024 * 1024)
    }

    private var conventionalCoverPath: String? {
        let folders: Set = ["OEBPS/images", "item/image"]
        let basenames: Set = ["cover", "cover-image", "cover_image", "i-cover", "front-cover"]
        let formats: Set = ["jpg", "jpeg", "png", "gif", "webp", "svg", "avif"]
        var match: String?
        for entry in archive where entry.type == .file {
            let path = entry.path as NSString
            let filename = path.lastPathComponent as NSString
            guard folders.contains(path.deletingLastPathComponent),
                  basenames.contains(filename.deletingPathExtension.lowercased()),
                  formats.contains(filename.pathExtension.lowercased()) else { continue }
            guard match == nil else { return nil }
            match = entry.path
        }
        return match
    }

    private static func read(_ path: String, from archive: Archive, limit: Int) throws -> Data? {
        guard let entry = archive[path], entry.type == .file else { return nil }
        guard entry.uncompressedSize <= limit else { throw ReadError.entryTooLarge }
        var data = Data()
        _ = try archive.extract(entry) { chunk in
            guard chunk.count <= limit - data.count else { throw ReadError.entryTooLarge }
            data.append(chunk)
        }
        return data.isEmpty ? nil : data
    }

    // Resolve references inside the ZIP, relative to the OPF location in the manifest case.
    private static func resolve(_ reference: String, relativeTo base: String = "") -> String? {
        guard let url = URLComponents(string: reference), url.scheme == nil, url.host == nil,
              !url.percentEncodedPath.isEmpty, !url.percentEncodedPath.hasPrefix("/") else { return nil }
        var components = base.split(separator: "/").dropLast().map(String.init)
        for encoded in url.percentEncodedPath.split(separator: "/") {
            guard let segment = encoded.removingPercentEncoding, !segment.contains("/"),
                  !segment.contains("\\"), !segment.contains("\0") else { return nil }
            switch segment {
            case ".": continue
            case "..":
                guard !components.isEmpty else { return nil }
                components.removeLast()
            default: components.append(segment)
            }
        }
        return components.isEmpty ? nil : components.joined(separator: "/")
    }
}

private final class PackageParser: NSObject, XMLParserDelegate {
    struct Image {
        let id: String?
        let href: String
        let properties: [Substring]
    }

    private static let dublinCore = "http://purl.org/dc/elements/1.1/"
    private var elements: [String] = []
    private var creatorText: String?
    private(set) var rootfile: String?
    private(set) var author: String?
    private(set) var legacyCoverID: String?
    private(set) var images: [Image] = []

    static func parse(_ data: Data) -> PackageParser? {
        let parser = XMLParser(data: data)
        let delegate = PackageParser()
        parser.shouldProcessNamespaces = true
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = delegate
        return parser.parse() ? delegate : nil
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        elements.append(elementName)
        switch elements {
        case ["container", "rootfiles", "rootfile"]:
            if rootfile == nil { rootfile = attributes["full-path"]?.nonBlank }
        case ["package", "metadata", "creator"] where namespaceURI == Self.dublinCore:
            if author == nil { creatorText = "" }
        case ["package", "metadata", "meta"] where attributes["name"] == "cover":
            if legacyCoverID == nil { legacyCoverID = attributes["content"]?.nonBlank }
        case ["package", "manifest", "item"]:
            if let href = attributes["href"]?.nonBlank, attributes["media-type"]?.hasPrefix("image/") == true {
                let properties = (attributes["properties"] ?? "").split(whereSeparator: \.isWhitespace)
                images.append(Image(id: attributes["id"], href: href, properties: properties))
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { creatorText?.append(string) }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        if elements == ["package", "metadata", "creator"], let text = creatorText {
            author = text.nonBlank
            creatorText = nil
        }
        _ = elements.popLast()
    }
}

private extension String {
    var nonBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
