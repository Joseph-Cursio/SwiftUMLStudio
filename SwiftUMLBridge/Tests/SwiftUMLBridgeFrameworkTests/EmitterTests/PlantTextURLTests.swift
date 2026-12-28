import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// A script whose encoded text is `encoded`, so that a test can choose the length of its address.
private struct EncodedScript: DiagramOutputting {
    let encoded: String
    var format = DiagramFormat.plantuml
    let text = "@startuml\n@enduml"

    func encodeText() -> String { encoded }
}

/// planttext.com's addresses hold the whole diagram, and one that is too long is never made. These
/// tests only build addresses. Nothing here may open one: that contacts planttext.com.
@Suite("planttext.com addresses")
struct PlantTextURLTests {

    static let pages: [(format: BrowserPresentationFormat, address: String)] = [
        (.default, "https://www.planttext.com/?text="),
        (.png, "https://www.planttext.com/api/plantuml/png/"),
        (.svg, "https://www.planttext.com/api/plantuml/svg/"),
    ]

    @Test("each form has its page and the encoded diagram", arguments: pages)
    func address(format: BrowserPresentationFormat, page: String) throws {
        let script = DiagramScript(
            items: SyntaxStructure.create(from: "struct Order {}")?.substructure ?? [], configuration: .default
        )
        let url = try #require(try PlantTextURL.url(for: script, as: format))
        #expect(url.absoluteString == page + script.encodeText())
        #expect(url.absoluteString.count > page.count + 20)
    }

    @Test("an address of exactly the limit is made", arguments: pages)
    func atTheLimit(format: BrowserPresentationFormat, page: String) throws {
        let script = EncodedScript(encoded: String(repeating: "a", count: 8_000 - page.count))
        let url = try #require(try PlantTextURL.url(for: script, as: format))
        #expect(url.absoluteString.count == 8_000)
    }

    @Test("one character more is too long, and the error says how long", arguments: pages)
    func pastTheLimit(format: BrowserPresentationFormat, page: String) {
        let script = EncodedScript(encoded: String(repeating: "a", count: 8_001 - page.count))
        #expect(throws: PlantTextURL.TooLong(length: 8_001)) {
            try PlantTextURL.url(for: script, as: format)
        }
    }

    @Test("a diagram in another format has none, at any size", arguments: [DiagramFormat.mermaid, .nomnoml, .svg])
    func otherFormats(format: DiagramFormat) throws {
        let script = EncodedScript(encoded: String(repeating: "a", count: 9_000), format: format)
        #expect(try PlantTextURL.url(for: script, as: .default) == nil)
    }

    /// The encoding compresses, so the limit is on the address and not on the text.
    @Test("text longer than the limit fits when it compresses to less")
    func compressedText() throws {
        let source = (1...300).map { "struct Order\($0) { let total: Int }" }.joined(separator: "\n")
        let script = DiagramScript(
            items: SyntaxStructure.create(from: source)?.substructure ?? [], configuration: .default
        )
        #expect(script.text.count > PlantTextURL.maximumLength)
        #expect(try PlantTextURL.url(for: script, as: .default) != nil)
    }
}
