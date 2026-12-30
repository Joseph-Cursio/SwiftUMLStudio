@testable import SwiftUMLBridgeFramework
import Testing

@Suite("ERModelExtractor")
struct ERModelExtractorTests {

    // MARK: - Entity discovery

    @Test("detects a single @Model class")
    func singleModelClass() throws {
        let source = """
        import SwiftData

        @Model
        final class Note {
            var title: String = ""
            init() {}
        }
        """
        let model = ERModelExtractor.extract(from: source)
        #expect(model.entities.count == 1)
        let entity = try #require(model.entities.first)
        #expect(entity.name == "Note")
    }

    @Test("ignores classes without @Model")
    func ignoresNonModelClasses() {
        let source = """
        final class NotAModel {
            var title: String = ""
        }
        @Model final class Real { var value: Int = 0 }
        """
        let model = ERModelExtractor.extract(from: source)
        #expect(model.entities.map(\.name) == ["Real"])
    }

    // MARK: - Attribute extraction

    @Test("extracts plain attributes with their types")
    func plainAttributes() throws {
        let source = """
        @Model final class Book {
            var title: String = ""
            var pageCount: Int = 0
            var publishedAt: Date = Date()
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let book = try #require(model.entities.first { $0.name == "Book" })
        #expect(book.attributes.count == 3)
        #expect(book.attributes.contains { $0.name == "title" && $0.type == "String" })
        #expect(book.attributes.contains { $0.name == "pageCount" && $0.type == "Int" })
        #expect(book.attributes.contains { $0.name == "publishedAt" && $0.type == "Date" })
    }

    @Test("marks optional attributes")
    func optionalAttributes() throws {
        let source = """
        @Model final class Author {
            var name: String = ""
            var bio: String?
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let entity = try #require(model.entities.first)
        let bio = try #require(entity.attributes.first { $0.name == "bio" })
        #expect(bio.isOptional)
        #expect(bio.type == "String")
    }

    @Test("flags @Attribute(.unique) as unique and primary key")
    func uniqueAttributeIsPrimaryKey() throws {
        let source = """
        @Model final class User {
            @Attribute(.unique) var handle: String = ""
            var name: String = ""
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let entity = try #require(model.entities.first)
        let handle = try #require(entity.attributes.first { $0.name == "handle" })
        #expect(handle.isUnique)
        #expect(handle.isPrimaryKey)
    }

    @Test("flags bare `id` property as primary key even without @Attribute")
    func idIsPrimaryKey() throws {
        let source = """
        @Model final class Entry {
            var id: UUID = UUID()
            var title: String = ""
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let entity = try #require(model.entities.first)
        let idAttribute = try #require(entity.attributes.first { $0.name == "id" })
        #expect(idAttribute.isPrimaryKey)
        #expect(idAttribute.isUnique == false)
    }

    @Test("flags @Transient attributes")
    func transientAttributes() throws {
        let source = """
        @Model final class Cached {
            var name: String = ""
            @Transient var preview: String = ""
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let entity = try #require(model.entities.first)
        let preview = try #require(entity.attributes.first { $0.name == "preview" })
        #expect(preview.isTransient)
    }

    // MARK: - Relationship extraction

    @Test("to-many property yields a zero-or-many relationship")
    func toManyRelationship() throws {
        let source = """
        @Model final class Author {
            @Relationship(inverse: \\Book.author)
            var books: [Book] = []
        }
        @Model final class Book {
            var title: String = ""
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let relationship = try #require(model.relationships.first)
        #expect(relationship.from == "Author")
        #expect(relationship.toEntity == "Book")
        #expect(relationship.toCardinality == .zeroOrMany)
        #expect(relationship.label == "books")
        #expect(relationship.inverseLabel == "author")
    }

    @Test("optional to-one property yields a zero-or-one relationship")
    func optionalToOneRelationship() throws {
        let source = """
        @Model final class Profile { var handle: String = "" }
        @Model final class Book {
            @Relationship(inverse: \\Profile.book)
            var profile: Profile?
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let relationship = try #require(model.relationships.first { $0.from == "Book" })
        #expect(relationship.toCardinality == .zeroOrOne)
    }

    @Test("required to-one property yields an exactly-one relationship")
    func requiredToOneRelationship() throws {
        let source = """
        @Model final class Country { var name: String = "" }
        @Model final class City {
            @Relationship(inverse: \\Country.capital)
            var country: Country
        }
        """
        let model = ERModelExtractor.extract(from: source)
        let relationship = try #require(model.relationships.first { $0.from == "City" })
        #expect(relationship.toCardinality == .exactlyOne)
    }

    @Test("implicit relationship is detected when target type is @Model")
    func implicitRelationshipAgainstModelType() throws {
        let source = """
        @Model final class A { var value: Int = 0 }
        @Model final class B {
            var ref: A?
        }
        """
        let model = ERModelExtractor.extract(from: source)
        #expect(model.relationships.count == 1)
        let relationship = try #require(model.relationships.first)
        #expect(relationship.from == "B")
        #expect(relationship.toEntity == "A")
        #expect(relationship.label == "ref")
    }

    @Test("implicit inverse is deduped against explicit owner")
    func implicitInverseIsDeduped() throws {
        let source = """
        @Model final class Author {
            @Relationship(inverse: \\Book.author)
            var books: [Book] = []
        }
        @Model final class Book {
            var author: Author?
        }
        """
        let model = ERModelExtractor.extract(from: source)
        #expect(model.relationships.count == 1)
        let relationship = try #require(model.relationships.first)
        #expect(relationship.label == "books")
    }

    /// `"\r\n"` is a single `Character` that is not equal to `"\n"`, so a
    /// line break straight after the key path must still end the name.
    @Test("inverse key path ends at a line break of any style", arguments: ["\n", "\r\n", "\r"])
    func inverseEndsAtLineBreak(lineBreak: String) throws {
        let source = [
            "@Model class Author {",
            "    @Relationship(inverse: \\Book.author",
            "        , deleteRule: .cascade) var books: [Book] = []",
            "}",
            "@Model class Book {",
            "    var author: Author?",
            "}",
        ].joined(separator: lineBreak)
        let model = ERModelExtractor.extract(from: source)
        #expect(model.relationships.count == 1)
        let relationship = try #require(model.relationships.first)
        #expect(relationship.label == "books")
        #expect(relationship.inverseLabel == "author")
    }

    @Test("backtick-escaped inverse is deduped against its declared property")
    func backtickInverseIsDeduped() throws {
        let source = """
        @Model final class Author {
            @Relationship(inverse: \\Book.`default`)
            var books: [Book] = []
        }
        @Model final class Book {
            var `default`: Author?
        }
        """
        let model = ERModelExtractor.extract(from: source)
        #expect(model.relationships.count == 1)
        let relationship = try #require(model.relationships.first)
        #expect(relationship.inverseLabel == "`default`")
    }

    @Test("property referring to a non-@Model type stays an attribute")
    func nonModelReferenceIsAttribute() throws {
        let source = """
        @Model final class Thing {
            var tag: String = ""
            var metadata: Metadata = Metadata()
        }
        struct Metadata { var count: Int = 0 }
        """
        let model = ERModelExtractor.extract(from: source)
        let thing = try #require(model.entities.first { $0.name == "Thing" })
        #expect(thing.attributes.map(\.name).sorted() == ["metadata", "tag"])
        #expect(model.relationships.isEmpty)
    }

    // MARK: - Type unwrapping

    @Test("the type says what a relationship is to, and how many", arguments: [
        ("Array<Book>", ERCardinality.zeroOrMany), ("Swift.Array<Book>", .zeroOrMany), ("Set<Book>", .zeroOrMany),
        ("[Book]?", .zeroOrMany), ("Optional<[Book]>", .zeroOrMany), ("[Book?]", .zeroOrMany),
        ("[[Book]]", .zeroOrMany),
        ("Optional<Book>", .zeroOrOne), ("Book!", .zeroOrOne), ("(Book)?", .zeroOrOne), ("(Book)", .exactlyOne),
    ])
    func typeOfRelationship(type: String, cardinality: ERCardinality) {
        let relationships = ERModelExtractor.extract(from: """
            @Model final class Author { var it: \(type) }
            @Model final class Book {}
            """).relationships
        #expect(relationships.map(\.toEntity) == ["Book"])
        #expect(relationships.map(\.toCardinality) == [cardinality])
    }
}
