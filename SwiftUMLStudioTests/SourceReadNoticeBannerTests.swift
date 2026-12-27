import Foundation
import SwiftUMLBridgeFramework
@testable import SwiftUMLStudio
import Testing

/// A file with `[` nested past the parsers' limit is drawn with those brackets read as spaces
/// (#148), and one nested too deep to follow is drawn only up to there (#307), so the banner is the
/// only sign in Studio that it was not read as written.
@Suite("SourceReadNoticeBanner")
@MainActor
struct SourceReadNoticeBannerTests {
    static let notice = "/Users/me/Grid.swift:2:25: a `[` nested more than 10 deep in other `[`. It and each such "
        + "`[` after it in the file were read as spaces, with their `]`, as each one doubles the time a parse takes"

    static let unreadNotice = "/Users/me/Deep.swift:7:523: code nested more than 256 levels deep, counting each `(`, "
        + "`[`, `{`, generic `<` and `#if` around it. The rest of the file, from here on, was not read as "
        + "code, so the types, calls and imports in it are missing from the diagram"

    @Test("a notice names its file, line and column")
    func place() throws {
        let place = try #require(SourceReadNoticeBanner.Place(notice: Self.notice))
        #expect(place.file == "/Users/me/Grid.swift")
        #expect(place.line == 2 && place.column == 25)
        #expect(place.label == "Grid.swift, line 2, column 25")
    }

    @Test("a path holding a colon is read whole")
    func colonInPath() throws {
        let place = try #require(SourceReadNoticeBanner.Place(notice: "/tmp/a:b/Grid.swift:7:3: a `[`"))
        #expect(place.file == "/tmp/a:b/Grid.swift" && place.line == 7 && place.column == 3)
    }

    @Test("a notice without a place is not shown")
    func noPlace() {
        #expect(SourceReadNoticeBanner.Place(notice: "something else") == nil)
        #expect(SourceReadNoticeBanner.places(
            for: ["something else"], of: .bracketsReadAsSpaces, isGenerating: false
        ) == nil)
    }

    @Test("no banner while generating or with no notices")
    func hidden() {
        func places(_ notices: [String], isGenerating: Bool) -> [SourceReadNoticeBanner.Place]? {
            SourceReadNoticeBanner.places(for: notices, of: .bracketsReadAsSpaces, isGenerating: isGenerating)
        }
        #expect(places([Self.notice], isGenerating: true) == nil)
        #expect(places([], isGenerating: false) == nil)
        #expect(places([Self.notice], isGenerating: false)?.count == 1)
    }

    /// The two say opposite things about the rest of the file, so neither may list the other's.
    @Test("each kind of notice has its own places")
    func placesByKind() {
        let notices = [Self.notice, Self.unreadNotice]
        #expect(SourceReadNoticeBanner.places(for: notices, of: .bracketsReadAsSpaces, isGenerating: false)?
            .map(\.label) == ["Grid.swift, line 2, column 25"])
        #expect(SourceReadNoticeBanner.places(for: notices, of: .restOfFileUnread, isGenerating: false)?
            .map(\.label) == ["Deep.swift, line 7, column 523"])
    }

    @Test("the text says what was read as spaces and what can look different")
    func bracketsText() {
        let headline = SourceReadNoticeBanner.headline(for: .bracketsReadAsSpaces)
        #expect(headline == "Deeply nested brackets read as spaces")
        let detail = SourceReadNoticeBanner.detail(for: .bracketsReadAsSpaces)
        #expect(detail.contains("was read as a space"))
        #expect(detail.contains("a call written that deep can be missing"))
    }

    @Test("the text says the rest of a file nested too deep was not read")
    func unreadText() {
        let headline = SourceReadNoticeBanner.headline(for: .restOfFileUnread)
        #expect(headline == "Part of a file is missing from this diagram")
        #expect(SourceReadNoticeBanner.detail(for: .restOfFileUnread).contains("was not read"))
    }
}
