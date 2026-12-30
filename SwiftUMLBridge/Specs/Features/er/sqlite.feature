# Living documentation of the ER diagram `swiftumlbridge er` draws of SQLite.swift tables, run as tests by
# SwiftUMLBridgeSpecs: see Specs/README.md.

Feature: An ER diagram draws SQLite.swift tables
  swiftumlbridge er draws a box for each `Table("name")`, with a row for each `Expression` beside it.

  Rule: A table is read with the columns in the same type

    Scenario: A table alone in its type has the columns beside it
      Given the Swift source:
        """swift
        enum Users {
            static let table = Table("users")
            static let id = Expression<Int64>("id")
            static let email = Expression<String?>("email")
        }
        """
      Then the entities are:
        | entity | attribute | type    | marker |
        | users  | id        | Int64   | PK     |
        | users  | email     | String? |        |

    # Nothing tells which table a column is in, so neither has any, and nothing says so.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/380
    @undecided
    Scenario: Two tables in one type have no columns
      Given the Swift source:
        """swift
        enum Schema {
            static let users = Table("users")
            static let posts = Table("posts")
            static let id = Expression<Int64>("id")
        }
        """
      Then the entities are:
        | entity | attribute | type |
        | users  |           |      |
        | posts  |           |      |

    # Today there are no entities, and the command fails.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/380
    @wip
    Scenario: A table that isn't in a type
      Given the Swift source:
        """swift
        let users = Table("users")
        let id = Expression<Int64>("id")
        """
      Then the entities are:
        | entity | attribute | type  | marker |
        | users  | id        | Int64 | PK     |

    # The user guide says that foreign keys are matched by name. The code says that none are, on purpose.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/380
    @undecided
    Scenario: A foreign key has no line
      Given the Swift source:
        """swift
        enum Users {
            static let table = Table("users")
            static let id = Expression<Int64>("id")
        }
        enum Posts {
            static let table = Table("posts")
            static let userId = Expression<Int64>("user_id")
        }
        """
      Then the ER diagram has no relationships
