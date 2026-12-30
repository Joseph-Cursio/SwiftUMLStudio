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
        ERModelExtractor.extract(from: source).relationships.map(\.line)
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
        ("var books: [Book]", "var author: Author?; @Relationship(inverse: nil) var editor: Author?",
         ["Book }o--o| Author : editor", "Author ||--o{ Book : books", "Book }o--o| Author : author"]),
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

    @Test("a property with inverse: nil doesn't keep the others from being paired")
    func besideOneWithoutInverse() {
        #expect(lines("var books: [Book]?", "var author: Author?; @Relationship(inverse: nil) var editor: Author?")
            == ["Book }o--o| Author : editor", "Author |o--o{ Book : books"])
    }

    @Test("a model declared in both clauses of an #if has each relationship once")
    func modelInEachClause() {
        #expect(lines("""
            @Model final class Author { var books: [Book] }
            #if DEBUG
            @Model final class Book { var author: Author? }
            #else
            @Model final class Book { var author: Author?; var pages = 0 }
            #endif
            """) == ["Author |o--o{ Book : books"])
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
}

extension ERRelationship {
    /// The relationship as Mermaid draws it.
    var line: String {
        let from = ERScript.mermaidLeftSymbol(for: fromCardinality)
        let end = ERScript.mermaidRightSymbol(for: toCardinality)
        return "\(self.from) \(from)--\(end) \(toEntity) : \(label)"
    }
}
