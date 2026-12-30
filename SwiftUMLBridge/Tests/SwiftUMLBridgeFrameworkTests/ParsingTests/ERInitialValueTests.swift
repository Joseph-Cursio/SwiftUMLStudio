@testable import SwiftUMLBridgeFramework
import Testing

/// A property with no written type isn't left out of an ER diagram: its initial value tells the type,
/// or it is `Any` (#340).
@Suite("The ER reader tells a type from the initial value")
struct ERInitialValueTests {

    private func attributes(_ members: String, beside declarations: String = "") -> [String] {
        let model = ERModelExtractor.extract(from: """
            \(declarations)
            @Model final class Book {
                \(members)
            }
            """)
        return model.entities.flatMap(\.attributes).map { "\($0.name): \($0.type)\($0.isOptional ? "?" : "")" }
    }

    /// Each type is the one SwiftData's own schema gives.
    @Test("the value tells the type", arguments: [
        ("0", "Int"), ("-1", "Int"), ("(1)", "Int"), ("24 * 60 * 60", "Int"), ("Int.max", "Int"),
        ("9.99", "Double"), ("-0.5", "Double"), ("1 / 2.0", "Double"), ("5 as Double", "Double"),
        ("false", "Bool"), ("!true", "Bool"),
        (#""""#, "String"), (##"#"a"#"##, "String"), (#""a\(1)""#, "String"), (#""a" + "b""#, "String"),
        ("UUID().uuidString", "String"),
        ("Date()", "Date"), ("Date.init()", "Date"), ("Date.now", "Date"), ("Catalog.Code()", "Catalog.Code"),
        ("Pair<Int, String>()", "Pair<Int, String>"), (#"URL(string: "x")!"#, "URL"),
        ("[String]()", "[String]"), ("[String].init()", "[String]"), ("[[Int]]()", "[[Int]]"),
        ("[String: Int]()", "[String: Int]"), ("Set<String>()", "Set<String>"), ("[] as [String]", "[String]"),
        (#"["a", "b"]"#, "[String]"), ("[1, 2.5]", "[Double]"), (#"["a": 1]"#, "[String: Int]"),
        ("5 as Int?", "Int?"), ("value as? Int", "Int?"), ("(5 as Int?)!", "Int"),
        ("(5 as Optional<Int>)!", "Int"), ("5 as (Int)", "Int"), ("Optional(5)", "Int?"), ("Set([1, 2])", "Set<Int>"),
        ("Array(repeating: 0, count: 3)", "[Int]"), (#"NSLocalizedString("a", comment: "")"#, "String"),
    ])
    func toldByValue(value: String, type: String) {
        #expect(attributes("var it = \(value)") == ["it: \(type)"])
    }

    @Test("a value that doesn't tell the type gives Any", arguments: [
        "makeCode()", "defaultTitle", "Defaults.title", "Genre.fiction.rawValue", "Code.make()", "Date.formats",
        "flag ? 1 : 2", "{ 1 }()", "[makeCode()]", #"["a", 1]"#, "Date() + 5", "1 << 3", "-offset", "order.uuidString",
        "1 < 2", "Date().timeIntervalSince1970", "Set(tags)", "Dictionary(pairs) { $1 }", "[1] as Set", "[1] as [_]",
        "Unread.Units(rawValue: 1)",
    ])
    func notTold(value: String) {
        #expect(attributes("var it = \(value)") == ["it: Any"])
    }

    @Test("only a case of an enum in the file is of the enum's type")
    func enumCases() {
        let declarations = """
            enum Genre { case fiction; static let count = 3 }
            enum Shop { enum State { case open } }
            enum Date { static let now = 0 }
            """
        #expect(attributes("var it = Genre.fiction", beside: declarations) == ["it: Genre"])
        #expect(attributes("var it = Shop.State.open", beside: declarations) == ["it: Shop.State"])
        let payload = "enum Status { case active, custom(String) }\nextension Date { var week: Int { 1 } }"
        #expect(attributes("var it = Status.active", beside: payload) == ["it: Status"])
        #expect(attributes(#"var it = Status.custom("x")"#, beside: payload) == ["it: Status"])
        #expect(attributes("var it = Date.now", beside: payload) == ["it: Date"])
        #expect(attributes("var it = UUID().uuidString", beside: "struct UUID { var uuidString = 5 }") == ["it: Any"])
        #expect(attributes("var it = Genre.count", beside: declarations) == ["it: Any"])
        #expect(attributes("var it = Date.now", beside: declarations) == ["it: Any"])
    }

    @Test("a failable initializer gives an optional", arguments: [
        (#"URL(string: "x")"#, "URL?"), (#"UUID(uuidString: "x")"#, "UUID?"), (#"Int("5")"#, "Int?"),
        ("Int(exactly: 5.5)", "Int?"), (#"Decimal(string: "1")"#, "Decimal?"), ("Genre(rawValue: 1)", "Genre?"),
        (#"[URL(string: "a")]"#, "[URL?]"), ("Int(5.5)", "Int"), (#"URL(fileURLWithPath: "x")"#, "URL"),
        ("Options(rawValue: 1)", "Options"), (#"Int64("5")"#, "Int64?"), (#"UInt8("5" + "6")"#, "UInt8?"),
        ("Int64(5)", "Int64"), ("String(bytes: [1], encoding: .utf8)", "String?"),
        ("URL(dataRepresentation: Data(), relativeTo: nil)", "URL?"),
    ])
    func failable(value: String, type: String) {
        let declarations = "enum Genre: Int { case fiction }\nstruct Options: OptionSet { let rawValue: Int }"
        #expect(attributes("var it = \(value)", beside: declarations) == ["it: \(type)"])
    }

    @Test("an initializer of a type that may be the project's own isn't taken for Foundation's")
    func typeInOneClause() {
        #expect(attributes(
            #"var it = URL(string: "x")"#, beside: "#if DEBUG\nstruct URL { init(string: String) {} }\n#endif"
        ) == ["it: URL"])
    }

    @Test("a clause that tells the type is used if the first one doesn't")
    func clauses() {
        #expect(attributes("""
            #if DEBUG
            var pages = makePages()
            #else
            var pages: Int = 0
            #endif
            """) == ["pages: Int"])
    }

    @Test("the value tells a relationship too", arguments: [
        ("[Page]()", ERCardinality.zeroOrMany), ("Set<Page>()", .zeroOrMany), ("Page()", .exactlyOne),
        ("nil as Page?", .zeroOrOne),
    ])
    func relationships(value: String, cardinality: ERCardinality) {
        for attribute in ["", "@Relationship "] {
            let model = ERModelExtractor.extract(from: """
                @Model final class Book { \(attribute)var it = \(value) }
                @Model final class Page {}
                """)
            #expect(model.relationships.map(\.toEntity) == ["Page"])
            #expect(model.relationships.map(\.toCardinality) == [cardinality])
            #expect(model.entities.flatMap(\.attributes).isEmpty)
        }
    }

    @Test("a relationship whose type isn't told is an attribute, as there is nothing to draw it to")
    func relationshipOfUnknownType() {
        #expect(attributes("@Relationship var it = makePages()") == ["it: Any"])
    }

    @Test("models inside a class or another model are entities")
    func nestedModels() {
        let model = ERModelExtractor.extract(from: """
            final class Library {
                final class Archive { @Model final class Scroll { var text = "" } }
                @Model final class Book {
                    var pages = [Page]()
                    @Model final class Page { var number = 0 }
                }
            }
            """)
        #expect(model.entities.map(\.name) == ["Scroll", "Book", "Page"])
        #expect(model.entities.map { $0.attributes.map(\.name) } == [["text"], [], ["number"]])
        #expect(model.relationships.map(\.label) == ["pages"])
    }
}
