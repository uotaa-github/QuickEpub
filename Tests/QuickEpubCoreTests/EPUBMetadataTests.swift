import Foundation
import QuickEpubCore
import XCTest
import ZIPFoundation

final class EPUBMetadataTests: XCTestCase {
    private let coverImage = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aNo0AAAAASUVORK5CYII=")!

    func testEPUB3CoverInOEBPSImagesAndAuthorPriority() throws {
        let epub = try metadata(packagePath: "OEBPS/book.opf", metadata: "<dc:creator>OPF author</dc:creator>",
                                manifest: #"<item id="picture" properties="cover-image" href="images/Book%20Cover.png" media-type="image/png"/>"#,
                                imagePaths: ["OEBPS/images/Book Cover.png"])
        XCTAssertEqual(epub.cover, coverImage)
        XCTAssertEqual(epub.author, "OPF author")
    }

    func testEPUB2CoverInItemImageViaRelativePath() throws {
        let epub = try metadata(packagePath: "item/content/book.opf", metadata: #"<meta name="cover" content="picture"/>"#,
                                manifest: #"<item id="picture" href="../image/front.png" media-type="image/png"/>"#,
                                imagePaths: ["item/image/front.png"])
        XCTAssertEqual(epub.cover, coverImage)
        XCTAssertEqual(epub.author, "Filename author")
    }

    func testConventionalCoverInEitherFolderWithoutManifestDesignation() throws {
        for path in ["OEBPS/images/cover.png", "item/image/i-cover.png"] {
            let epub = try metadata(packagePath: "book.opf", metadata: "", manifest: "", imagePaths: [path])
            XCTAssertEqual(epub.cover, coverImage, path)
        }
    }

    func testNoCoverForInteriorArtOrAmbiguousCoverNames() throws {
        for paths in [["item/image/page01.png"], ["item/image/cover.png", "OEBPS/images/cover.png"]] {
            let epub = try metadata(packagePath: "book.opf", metadata: "", manifest: "", imagePaths: paths)
            XCTAssertNil(epub.cover)
        }
    }

    private func metadata(packagePath: String, metadata: String, manifest: String, imagePaths: [String]) throws -> EPUBMetadata {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("[Filename author] Test.epub")
        let archive = try Archive(url: url, accessMode: .create)
        func add(_ data: Data, at path: String, compression: CompressionMethod = .deflate) throws {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: compression) { offset, count in
                data.subdata(in: Int(offset)..<(Int(offset) + count))
            }
        }
        try add(Data("application/epub+zip".utf8), at: "mimetype", compression: .none)
        let container = """
        <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
          <rootfiles><rootfile full-path="\(packagePath)" media-type="application/oebps-package+xml"/></rootfiles>
        </container>
        """
        let opf = """
        <package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/">
          <metadata>\(metadata)</metadata><manifest>\(manifest)</manifest>
        </package>
        """
        try add(Data(container.utf8), at: "META-INF/container.xml")
        try add(Data(opf.utf8), at: packagePath)
        for path in imagePaths { try add(coverImage, at: path) }
        return EPUBMetadata(url: url)
    }
}
