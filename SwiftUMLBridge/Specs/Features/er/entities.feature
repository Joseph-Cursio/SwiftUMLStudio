# Living documentation of what `swiftumlbridge er` draws for SwiftData, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: An ER diagram draws SwiftData models, their attributes and their relationships
  swiftumlbridge er draws a box for each @Model class, with a row for each attribute, and a line for each relationship.
  PlantUML and Mermaid write a relationship the same way, with the type that declares the property first and the
  property's name last:

    Author ||--o{ Book : books         an author has any number of books
    Book }o--|| Author : author        a book has one author
    Book }o--o| Author : editor        a book has an editor or none

  The source isn't compiled, so what a property's type is goes by its name or its initial value. The command also reads
  Core Data, GRDB and SQLite.swift, which this file doesn't cover.

  Rule: A class with @Model is an entity

    Scenario: Only classes with @Model are entities
      Given the Swift source:
        """swift
        @Model final class Book {
            var title: String
        }
        final class Shelf {
            var room: String
        }
        struct Draft {
            var text: String
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |

    Scenario: The macro can be written with its module
      Given the Swift source:
        """swift
        @SwiftData.Model final class Book {
            var title: String
        }
        @MyKit.Model final class Page {
            var number: Int
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |

    Scenario: A model in an enum, such as a versioned schema, has its own name alone
      Given the Swift source:
        """swift
        enum SchemaV1: VersionedSchema {
            @Model final class Book {
                var title: String
            }
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |

    # A box goes by its name alone, so the second version's pages isn't drawn, but its relationship is. The first in the
    # source is usually the oldest. Any two models with one name are drawn like this.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/342
    @undecided
    Scenario: Of two versions of a model, the first one's attributes are drawn
      Given the Swift file "Schemas.swift":
        """swift
        enum SchemaV1: VersionedSchema {
            @Model final class Book {
                var title: String
            }
        }
        enum SchemaV2: VersionedSchema {
            @Model final class Book {
                var title: String
                var pages: Int
                @Relationship var author: Author
            }
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |
      And the ER diagram's relationships are:
        """
        Book }o--|| Author : author
        """

    # SwiftData lets a model inherit from another. The diagram doesn't show that a Trip is what a BusinessTrip is, nor
    # that it has a name, though it draws an "is a" line for Core Data's parent entities.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/342
    @undecided
    Scenario: A model that inherits from another is drawn on its own
      Given the Swift source:
        """swift
        @Model class Trip {
            var name: String
        }
        @Model final class BusinessTrip: Trip {
            var budget: Double
        }
        """
      Then the entities are:
        | entity       | attribute | type   |
        | Trip         | name      | String |
        | BusinessTrip | budget    | Double |
      And the ER diagram has no relationships

    Scenario: A model can be inside a class
      Given the Swift source:
        """swift
        final class Library {
            @Model final class Book {
                var title: String
            }
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |

    Scenario: An entity with nothing to store
      Given the Swift source:
        """swift
        @Model final class Book {}
        """
      Then the entities are:
        | entity | attribute | type |
        | Book   |           |      |

    # The command then fails with an error.
    Scenario: No models
      Given the Swift source:
        """swift
        struct Draft {
            var text: String
        }
        """
      Then there are no entities

  Rule: A property that SwiftData stores is an attribute

    Scenario: Stored properties, whatever their access and type
      Given the Swift source:
        """swift
        @Model final class Book {
            var title: String
            private var notes: String?
            var pages: Int
            var tags: [String]
            var ratings: [String: Int]
        }
        """
      Then the entities are:
        | entity | attribute | type          |
        | Book   | title     | String        |
        | Book   | notes     | String?       |
        | Book   | pages     | Int           |
        | Book   | tags      | [String]      |
        | Book   | ratings   | [String: Int] |

    Scenario: A computed or static property is not stored, and one with observers is
      Given the Swift source:
        """swift
        @Model final class Book {
            static let limit: Int = 10
            var title: String { didSet { check() } }
            var isLong: Bool { title.count > 40 }
            var heading: String {
                get { title }
                set { title = newValue }
            }
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |

    Scenario: The type can be told from a call to a type's name
      Given the Swift source:
        """swift
        @Model final class Book {
            var code = UUID()
            var added = Date()
        }
        """
      Then the entities are:
        | entity | attribute | type |
        | Book   | code      | UUID |
        | Book   | added     | Date |

    Scenario: The type can be told from a literal
      Given the Swift source:
        """swift
        @Model final class Book {
            var title = ""
            var pages = 0
            var price = 9.99
            var isRead = false
        }
        """
      Then the entities are:
        | entity | attribute | type   |
        | Book   | title     | String |
        | Book   | pages     | Int    |
        | Book   | price     | Double |
        | Book   | isRead    | Bool   |

    Scenario: The type can be told from a call to an array type
      Given the Swift source:
        """swift
        @Model final class Author {
            var tags = [String]()
            @Relationship(inverse: \Book.author) var books = [Book]()
        }
        @Model final class Book {
            var author: Author
        }
        """
      Then the entities are:
        | entity | attribute | type     |
        | Author | tags      | [String] |
        | Book   |           |          |
      And the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        """

    Scenario: The type can be told from other values
      Given the Swift source:
        """swift
        enum Genre {
            case fiction, other(String)
        }
        @Model final class Book {
            var genre = Genre.fiction
            var added = Date.now
            var tags = ["new", "signed"]
            var loan = 14 * 24 * 60
            var isbn = Catalog.Code()
            var shelves = Set<Int>()
            var rating = 5 as Double
            var site = URL(string: "https://swift.org")
        }
        """
      Then the entities are:
        | entity | attribute | type         |
        | Book   | genre     | Genre        |
        | Book   | added     | Date         |
        | Book   | tags      | [String]     |
        | Book   | loan      | Int          |
        | Book   | isbn      | Catalog.Code |
        | Book   | shelves   | Set<Int>     |
        | Book   | rating    | Double       |
        | Book   | site      | URL?         |

    # Only the compiler knows what makeCode() returns, and Defaults.title need not be a Defaults.
    Scenario: A type that the source doesn't tell is Any
      Given the Swift source:
        """swift
        @Model final class Book {
            var code = makeCode()
            var title = Defaults.title
        }
        """
      Then the entities are:
        | entity | attribute | type |
        | Book   | code      | Any  |
        | Book   | title     | Any  |

    Scenario: Each clause of an #if counts, and the first one's declaration is used
      Given the Swift source:
        """swift
        @Model final class Book {
            #if os(macOS)
            var cover: NSImage
            #else
            var cover: UIImage
            var page: Int
            #endif
        }
        """
      Then the entities are:
        | entity | attribute | type    |
        | Book   | cover     | NSImage |
        | Book   | page      | Int     |

  Rule: A key and a transient property are marked

    # It goes by the name alone. SwiftData has a key of its own, and lets two books have the same id.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/342
    @undecided
    Scenario: A property called id is marked as the primary key
      Given the Swift source:
        """swift
        @Model final class Book {
            var title: String
            var id: UUID
        }
        """
      Then the entities are:
        | entity | attribute | type   | marker |
        | Book   | title     | String |        |
        | Book   | id        | UUID   | PK     |

    # An entity has one primary key, and here two attributes are marked as one. The guide says that a unique attribute
    # is marked UK, which neither format ever does for SwiftData.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/342
    @undecided
    Scenario: A unique attribute is marked as a primary key
      Given the Swift source:
        """swift
        @Model final class Book {
            var id: UUID
            @Attribute(.unique) var isbn: String
            @Attribute(.externalStorage) var cover: Data
        }
        """
      Then the entities are:
        | entity | attribute | type   | marker |
        | Book   | id        | UUID   | PK     |
        | Book   | isbn      | String | PK     |
        | Book   | cover     | Data   |        |

    # SwiftData doesn't store it, so it is neither a key nor a relationship.
    Scenario: A transient property is marked, whatever its name and type
      Given the Swift source:
        """swift
        @Model final class Book {
            @Transient var id: Int = 0
            @Transient var sequel: Book?
        }
        """
      Then the entities are:
        | entity | attribute | type  | marker    |
        | Book   | id        | Int   | transient |
        | Book   | sequel    | Book? | transient |
      And the ER diagram has no relationships

  Rule: A property whose type is a model is a relationship

    Scenario: The type says how many there are
      Given the Swift source:
        """swift
        @Model final class Book {
            var publisher: Publisher
            var editor: Person?
            var translator: Optional<Person>
            var authors: [Person]
            var readers: Set<Person>
        }
        @Model final class Publisher {}
        @Model final class Person {}
        """
      Then the ER diagram's relationships are:
        """
        Book }o--|| Publisher : publisher
        Book }o--o| Person : editor
        Book }o--o| Person : translator
        Book ||--o{ Person : authors
        Book ||--o{ Person : readers
        """
      And the entities are:
        | entity    | attribute | type |
        | Book      |           |      |
        | Publisher |           |      |
        | Person    |           |      |

    # Without the attribute, Money is a type like String.
    Scenario: With @Relationship, the type needn't be a model in the source
      Given the Swift source:
        """swift
        @Model final class Book {
            @Relationship(deleteRule: .cascade) var notes: [Note]
            var price: Money
        }
        """
      Then the ER diagram's relationships are:
        """
        Book ||--o{ Note : notes
        """
      And the entities are:
        | entity | attribute | type  |
        | Book   | price     | Money |

    Scenario: The other model can be in another file
      Given the Swift file "Book.swift":
        """swift
        @Model final class Book {
            var author: Author?
        }
        """
      And the Swift file "Author.swift":
        """swift
        @Model final class Author {}
        """
      Then the ER diagram's relationships are:
        """
        Book }o--o| Author : author
        """

    # CloudKit needs a relationship to be optional, so this is common.
    Scenario: An optional array is a relationship to many
      Given the Swift source:
        """swift
        @Model final class Author {
            var books: [Book]? = []
        }
        @Model final class Book {}
        """
      Then the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        """

    Scenario Outline: A model can be written as <type>
      Given the Swift source:
        """swift
        enum Library {
            @Model final class Book {
                var author: <type>
            }
            @Model final class Author {}
        }
        typealias Writer = Library.Author
        """
      Then the ER diagram's relationships are:
        """
        Book }o--<end> Author : author
        """

      Examples:
        | type           | end  |
        | Library.Author | \|\| |
        | Writer         | \|\| |
        | Author!        | o\|  |

  Rule: Two properties that are inverses are one relationship

    Scenario: The side with @Relationship is drawn
      Given the Swift source:
        """swift
        @Model final class Author {
            @Relationship(inverse: \Book.author) var books: [Book]
        }
        @Model final class Book {
            var author: Author
        }
        """
      Then the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        """

    # A second property to the same model is a relationship of its own.
    Scenario: Only the inverse is left out
      Given the Swift source:
        """swift
        @Model final class Author {
            @Relationship(inverse: \Book.author) var books: [Book]
        }
        @Model final class Book {
            var author: Author
            var editor: Author?
        }
        """
      Then the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        Book }o--o| Author : editor
        """

    Scenario: Both sides can have @Relationship
      Given the Swift source:
        """swift
        @Model final class Author {
            @Relationship(inverse: \Book.author) var books: [Book]
        }
        @Model final class Book {
            @Relationship var author: Author
        }
        """
      Then the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        """

    # SwiftData finds an inverse that isn't named if there is only one that it can be.
    Scenario: An inverse needn't be named
      Given the Swift source:
        """swift
        @Model final class Author {
            var books: [Book]
        }
        @Model final class Book {
            var author: Author?
        }
        """
      Then the ER diagram's relationships are:
        """
        Author |o--o{ Book : books
        """

    # SwiftData finds no inverse for a property that must have a value, nor between two arrays if neither is optional.
    Scenario Outline: SwiftData doesn't take a property of type <type> for the inverse of an array
      Given the Swift source:
        """swift
        @Model final class Author {
            var books: [Book]
        }
        @Model final class Book {
            var author: <type>
        }
        """
      Then the ER diagram's relationships are:
        """
        Author ||--o{ Book : books
        Book <ends> Author : author
        """

      Examples:
        | type     | ends     |
        | Author   | }o--\|\| |
        | [Author] | \|\|--o{ |

    # As CloudKit needs them to be.
    Scenario: Two optional arrays are one relationship
      Given the Swift source:
        """swift
        @Model final class Student {
            var courses: [Course]?
        }
        @Model final class Course {
            var students: [Student]?
        }
        """
      Then the ER diagram's relationships are:
        """
        Student }o--o{ Course : courses
        """

    # Setting a line's order doesn't add it to the order's lines then, until the inverse is named.
    Scenario: SwiftData looks for no inverse in a model that names one itself
      Given the Swift source:
        """swift
        @Model final class Order {
            var lines: [Line]
        }
        @Model final class Line {
            var order: Order?
            @Relationship(inverse: \Product.line) var products: [Product]
        }
        @Model final class Product {
            var line: Line?
        }
        """
      Then the ER diagram's relationships are:
        """
        Line |o--o{ Product : products
        Order ||--o{ Line : lines
        Line }o--o| Order : order
        """

    Scenario Outline: The inverse says how many there are on its side, as <type> does
      Given the Swift source:
        """swift
        @Model final class Author {
            @Relationship(inverse: \Book.author) var books: [Book]
        }
        @Model final class Book {
            var author: <type>
        }
        """
      Then the ER diagram's relationships are:
        """
        Author <end>--o{ Book : books
        """

      Examples:
        | type     | end  |
        | Author?  | \|o |
        | [Author] | }o   |

    # SwiftData can't tell which property of Reader is the inverse here, so there are three.
    Scenario: Relationships that share a name are all drawn
      Given the Swift source:
        """swift
        @Model final class Author {
            var friend: Reader?
        }
        @Model final class Reader {
            var friend: Author?
            var idol: Author?
        }
        """
      Then the ER diagram's relationships are:
        """
        Author }o--o| Reader : friend
        Reader }o--o| Author : friend
        Reader }o--o| Author : idol
        """

  Rule: PlantUML and Mermaid draw the same entities

    # PlantUML puts the keys first. Mermaid can't write the ? of an optional, nor a type that starts
    # with a bracket.
    Scenario: One diagram in both formats
      Given the Swift source:
        """swift
        @Model final class Author {
            var name: String
            var id: UUID
            var tags: [String]
            var born: Date?
            @Transient var age: Int = 0
            var books: [Book]
        }
        @Model final class Book {
            var title: String
        }
        """
      Then the PlantUML ER diagram is:
        """
        @startuml
        entity "Author" {
          * id : UUID
          --
          name : String
          tags : [String]
          born : Date?
          age : Int <<transient>>
        }

        entity "Book" {
          title : String
        }

        Author ||--o{ Book : books
        @enduml
        """
      And the Mermaid ER diagram is:
        """
        erDiagram
            Author ||--o{ Book : books
            Author {
                String name
                UUID id PK
                _String_ tags
                Date born
                Int age "transient"
            }
            Book {
                String title
            }
        """
