import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// SwiftData's schema says which two properties are the sides of one relationship. Each case here is as
/// `Schema` in SwiftData gives it (#341).
@Suite("Two properties are one relationship where SwiftData has them as inverses")
struct ERRelationshipPairsTests {

    private func lines(_ author: String, _ book: String) -> [String] {
        lines("@Model final class Author { \(author) }\n@Model final class Book { \(book) }")
    }

    private func lines(_ source: String) -> [String] {
        ERModelExtractor.extract(from: source).relationships.map(line)
    }

    private func line(_ relationship: ERRelationship) -> String {
        let from = ERScript.mermaidLeftSymbol(for: relationship.fromCardinality)
        let end = ERScript.mermaidRightSymbol(for: relationship.toCardinality)
        return "\(relationship.from) \(from)--\(end) \(relationship.toEntity) : \(relationship.label)"
    }

    @Test("the only optional property to the other model is the inverse", arguments: [
        ("var books: [Book]", "var author: Author?", "Author |o--o{ Book : books"),
        ("var books: [Book]?", "var author: Author?", "Author |o--o{ Book : books"),
        ("var book: Book?", "var author: Author?", "Author |o--o| Book : book"),
        ("var book: Book?", "var authors: [Author]", "Author }o--o| Book : book"),
        ("@Relationship var books: [Book]", "@Relationship var author: Author?", "Author |o--o{ Book : books"),
        ("var books: [Book]", "@Relationship var author: Author?", "Book }o--o| Author : author"),
        ("var books: [Book]?", "var authors: [Author]?", "Author }o--o{ Book : books"),
        ("var books: [Book]", "var authors: [Author]?", "Author }o--o{ Book : books"),
    ])
    func inferred(author: String, book: String, expected: String) {
        #expect(lines(author, book) == [expected])
    }

    @Test("without an inverse each property is a relationship", arguments: [
        ("var books: [Book]", "var author: Author", ["Author ||--o{ Book : books", "Book }o--|| Author : author"]),
        ("var books: [Book]", "var authors: [Author]", ["Author ||--o{ Book : books", "Book ||--o{ Author : authors"]),
        ("var books: [Book]", "var author: Author?; var editor: Author?",
         ["Author ||--o{ Book : books", "Book }o--o| Author : author", "Book }o--o| Author : editor"]),
        ("@Relationship(inverse: nil) var books: [Book]", "var author: Author?",
         ["Author ||--o{ Book : books", "Book }o--o| Author : author"]),
        ("var books: [Book]", "@Relationship(inverse: nil) var author: Author?",
         ["Book }o--o| Author : author", "Author ||--o{ Book : books"]),
    ])
    func notInferred(author: String, book: String, expected: [String]) {
        #expect(lines(author, book) == expected)
    }

    @Test("a named inverse counts whatever its type, on either side", arguments: [
        ("@Relationship(inverse: \\Book.author) var books: [Book]", "var author: Author", "Author ||--o{ Book : books"),
        ("@Relationship(inverse: \\Book.authors) var books: [Book]", "var authors: [Author]?",
         "Author }o--o{ Book : books"),
        ("var books: [Book]", "@Relationship(inverse: \\Author.books) var author: Author?",
         "Book }o--o| Author : author"),
    ])
    func named(author: String, book: String, expected: String) {
        #expect(lines(author, book) == [expected])
    }

    /// SwiftData pairs neither, though `next` and `editor` are all that is left.
    @Test("what a named inverse leaves over isn't paired")
    func leftOver() {
        #expect(lines(
            "@Relationship(inverse: \\Book.author) var books: [Book]; var next: Book?",
            "var author: Author?; var editor: Author?"
        ) == ["Author |o--o{ Book : books", "Author }o--o| Book : next", "Book }o--o| Author : editor"])
    }

    @Test("a property that must have a value doesn't keep the others from being paired")
    func besideRequired() {
        #expect(lines("var books: [Book]?", "var owner: Author; var author: Author?")
            == ["Author |o--o{ Book : books", "Book }o--|| Author : owner"])
    }

    @Test("SwiftData looks for no inverse in a model that names one itself")
    func targetNamesAnInverse() {
        let others = """
            @Model final class Line {
                var order: Order?
                @Relationship(inverse: \\Product.line) var products: [Product]
            }
            @Model final class Product { var line: Line? }
            """
        #expect(lines("@Model final class Order { var lines: [Line] }\n\(others)")
            == ["Line |o--o{ Product : products", "Order ||--o{ Line : lines", "Line }o--o| Order : order"])
        // `lines` is optional too, so it is the inverse of `order`.
        #expect(lines("@Model final class Order { var lines: [Line]? }\n\(others)")
            == ["Line |o--o{ Product : products", "Order |o--o{ Line : lines"])
        #expect(lines("""
            @Model final class Person { var spouse: Person?; @Relationship(inverse: \\Pet.owner) var pets: [Pet] }
            @Model final class Pet { var owner: Person? }
            """) == ["Person |o--o{ Pet : pets", "Person }o--o| Person : spouse"])
    }

    @Test("two properties that name the same inverse are both drawn")
    func sameInverseTwice() {
        #expect(lines(
            "@Relationship(inverse: \\Book.author) var books: [Book]\n"
                + "@Relationship(inverse: \\Book.author) var drafts: [Book]",
            "var author: Author?"
        ) == ["Author |o--o{ Book : books", "Author |o--o{ Book : drafts"])
    }

    @Test("a model can have a relationship to itself")
    func toItself() {
        #expect(lines("@Model final class Page { var next: Page? }") == ["Page |o--o| Page : next"])
        #expect(lines("@Model final class Page { var links: [Page] }") == ["Page ||--o{ Page : links"])
        #expect(lines("@Model final class Page { var links: [Page]? }") == ["Page }o--o{ Page : links"])
        #expect(lines("@Model final class Page { var parent: Page?; var children: [Page] }")
            == ["Page }o--o| Page : parent", "Page ||--o{ Page : children"])
        #expect(lines("""
            @Model final class Page {
                var parent: Page?
                @Relationship(inverse: \\Page.parent) var children: [Page]
            }
            """) == ["Page |o--o{ Page : children"])
    }

    // MARK: - Across files

    private func model(of files: [String: String]) throws -> [String] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("er341-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let urls = try files.sorted { $0.key < $1.key }.map { name, text in
            let url = folder.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        let model = ERModelExtractor.extract(from: urls)
        return model.relationships.map(line)
            + model.entities.flatMap { entity in entity.attributes.map { "\(entity.name).\($0.name): \($0.type)" } }
    }

    @Test("models in several files are paired")
    func pairedAcrossFiles() throws {
        #expect(try model(of: [
            "A.swift": "@Model final class Book { var author: Author? }",
            "B.swift": "@Model final class Author { @Relationship(inverse: \\Book.author) var books: [Book] }",
        ]) == ["Author |o--o{ Book : books"])
    }

    @Test("a typealias in a file without models is followed, also through another")
    func aliasInAnotherFile() throws {
        #expect(try model(of: [
            "A.swift": "@Model final class Book { var author: Writer?; var genre = Genre.fiction }",
            "B.swift": "enum Library { @Model final class Author {} }",
            "C.swift": "typealias Writer = Person",
            "D.swift": "typealias Person = Library.Author\nenum Genre { case fiction }",
        ]) == ["Book }o--o| Author : author", "Book.genre: Genre"])
    }

    @Test("models in the extensions of a schema version see each other")
    func schemaVersion() throws {
        #expect(try model(of: [
            "A.swift": "extension SchemaV2 { @Model final class Book { var author: Author? } }",
            "B.swift": "extension SchemaV2 { @Model final class Author {} }",
            "C.swift": "enum SchemaV2: VersionedSchema {}",
        ]) == ["Book }o--o| Author : author"])
    }

    @Test("another type with a model's name isn't the model")
    func otherTypeWithTheName() throws {
        #expect(try model(of: [
            "A.swift": "@Model final class Tag {}",
            "B.swift": "@Model final class Book { struct Tag {}; var tag: Tag }",
            "C.swift": "struct Tag {}\n@Model final class Page { var tag: Tag }",
            "D.swift": "@Model final class Shelf { var tag: Tag }",
            "E.swift": "import Kit\n@Model final class Room { var tag: Kit.Tag }",
            "F.swift": "actor Tag {}\n@Model final class Desk { var tag: Tag }",
            "G.swift": "private typealias Tag = String\n@Model final class Lamp { private var tag: Tag }",
        ]) == [
            "Shelf }o--|| Tag : tag", "Book.tag: Tag", "Page.tag: Tag", "Room.tag: Kit.Tag", "Desk.tag: Tag",
            "Lamp.tag: Tag",
        ])
    }

    @Test("of several files that declare a type, the nearest counts")
    func nearestFile() throws {
        #expect(try model(of: [
            "App/Person.swift": "@Model final class Person { var address: Address? }",
            "App/Types/Address.swift": "struct Address: Codable {}",
            "Other/Address.swift": "@Model final class Address {}",
            "Other/Shop.swift": "@Model final class Shop { var address: Address? }",
        ]) == ["Shop }o--o| Address : address", "Person.address: Address"])
    }

    @Test("a model's name can be written with its module")
    func moduleQualified() throws {
        #expect(try model(of: [
            "A.swift": "@Model final class Author { @Relationship(inverse: \\Shop.Book.author) var all: [Shop.Book] }",
            "Shop/B.swift": "@Model final class Book { var author: Shop.Author? }",
            "C.swift": "import Shop\n@Model final class Shelf { var book: Shop.Book? }",
        ]) == ["Author |o--o{ Book : all", "Shelf }o--o| Book : book"])
    }

    @Test("a typealias can be for an array or an optional, and each file can have a private one of its own")
    func aliasForMany() throws {
        #expect(try model(of: [
            "A.swift": "typealias Books = [Book]\ntypealias MaybeAuthor = Author?",
            "B.swift": "@Model final class Author { @Relationship(inverse: \\Book.author) var books: Books }",
            "C.swift": "@Model final class Book { var author: MaybeAuthor }",
            "D.swift": "private typealias Item = Book\n@Model final class Shelf { private var item: Item? }",
            "E.swift": "private typealias Item = Book\n@Model final class Crate { private var item: Item? }",
        ]) == ["Author |o--o{ Book : books", "Shelf }o--o| Book : item", "Crate }o--o| Book : item"])
    }

    @Test("a model with a plain type in another clause of an #if is a model")
    func otherClause() {
        #expect(lines("""
            #if canImport(SwiftData)
            @Model final class Tag {}
            #else
            final class Tag {}
            #endif
            @Model final class Book { var tag: Tag? }
            """) == ["Book }o--o| Tag : tag"])
    }

    @Test("a typealias for one of two versions, each in a clause of an #if, is to a model")
    func aliasInEachClause() throws {
        #expect(try model(of: [
            "A.swift": "enum V1 { @Model final class Book {} }\nenum V2 { @Model final class Book {} }",
            "B.swift": "#if DEBUG\ntypealias Book = V1.Book\n#else\ntypealias Book = V2.Book\n#endif",
            "C.swift": "@Model final class Shelf { var books: [Book] }",
        ]) == ["Shelf ||--o{ Book : books"])
    }

    @Test("a typealias is found from a model in an extension of a type that another file declares")
    func aliasSeenFromExtension() throws {
        #expect(try model(of: [
            "A.swift": "enum V2 { @Model final class Genre {} }",
            "B.swift": "enum V3 {}\ntypealias Genre = V2.Genre",
            "C.swift": "extension V3 { @Model final class Book { var genre: Genre? } }",
        ]) == ["Book }o--o| Genre : genre"])
    }

    @Test("types are found in an extension, a superclass and an extension of a typealias")
    func placesOfTypes() throws {
        #expect(try model(of: [
            "A.swift": "@Model final class Book: Base { var kind: Kind; var state = State.on; var author: V2.Author? }",
            "B.swift": "extension Book { enum Kind { case long } }",
            "C.swift": "class Base { enum State { case on } }",
            "D.swift": "enum V2 {}\ntypealias Current = V2",
            "E.swift": "extension Current { @Model final class Author {} }",
            "F.swift": "@Model final class Kind {}",
        ]) == ["Book }o--o| Author : author", "Book.kind: Kind", "Book.state: State"])
    }

    /// Many files can have a `State` of their own, and reading them all for each model takes minutes (#341).
    @Test("only what a file can name is read of the other files")
    func readsOnlyWhatIsNamed() throws {
        ParsingStack.run {
            let files = [
                ERModelFile("@Model final class Book { enum State {}; var state: State; var tag: Tag }", at: nil),
                ERModelFile("struct Feature { struct State {} }", at: nil),
                ERModelFile("struct Tag { struct State {} }", at: nil),
            ]
            let types = ERModelLookup(for: 0, in: ERTypeIndex(files)).types
            let model = files[0].models[0].memberBlock
            #expect(types.meaning(of: ["State"], seenFrom: model) == .type(["Book", "State"]))
            #expect(types.meaning(of: ["Feature", "State"], seenFrom: model) == .nothing)
            #expect(types.meaning(of: ["Tag", "State"], seenFrom: model) == .type(["Tag", "State"]))
        }
    }

    @Test("the generator draws a relationship once if a file is read twice")
    func fileReadTwice() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("er341-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try "@Model final class Book { var author: Author? }"
            .write(to: folder.appendingPathComponent("Book.swift"), atomically: true, encoding: .utf8)
        try "typealias Books = [Book]\n@Model final class Author { var books: Books }"
            .write(to: folder.appendingPathComponent("Author.swift"), atomically: true, encoding: .utf8)
        var configuration = Configuration.default
        configuration.format = .mermaid
        let text = ERDiagramGenerator().generateScript(for: [folder.path, folder.path], with: configuration).text
        #expect(text.components(separatedBy: "--").count == 2)
        #expect(text.contains("Author |o--o{ Book : books"))
    }
}
