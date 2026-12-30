# Living documentation of the ER diagram `swiftumlbridge er` draws of GRDB records, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: An ER diagram draws GRDB records
  swiftumlbridge er draws a box for each type that conforms to one of GRDB's record protocols, and a line for each
  association.

  Rule: A record has its properties, and a line for each association

    Scenario: A team and its players
      Given the Swift source:
        """swift
        struct Team: Codable, FetchableRecord, PersistableRecord {
            var id: Int64
            var name: String?
            static let players = hasMany(Player.self)
        }
        struct Player: Codable, FetchableRecord, PersistableRecord {
            var id: Int64
        }
        """
      Then the entities are:
        | entity | attribute | type    | marker |
        | Team   | id        | Int64   | PK     |
        | Team   | name      | String? |        |
        | Player | id        | Int64   | PK     |
      And the ER diagram's relationships are:
        """
        Team ||--o{ Player : players
        """

    # Today there are no entities. GRDB's own demo app conforms in an extension, so the command fails on it.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/379
    @wip
    Scenario: A record that conforms in an extension
      Given the Swift source:
        """swift
        struct Player {
            var id: Int64
        }
        extension Player: Codable, FetchableRecord, PersistableRecord {}
        """
      Then the entities are:
        | entity | attribute | type  | marker |
        | Player | id        | Int64 | PK     |

    # Today isBig is drawn too, as if the table had it.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/379
    @wip
    Scenario: A computed property isn't a column
      Given the Swift source:
        """swift
        struct Team: Codable, FetchableRecord, PersistableRecord {
            var id: Int64
            var isBig: Bool { id > 3 }
        }
        """
      Then the entities are:
        | entity | attribute | type  | marker |
        | Team   | id        | Int64 | PK     |

    # GRDB's guide declares both sides, so each relationship has two lines.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/379
    @undecided
    Scenario: An association that both records declare has two lines
      Given the Swift source:
        """swift
        struct Team: Codable, FetchableRecord, PersistableRecord {
            var id: Int64
            static let players = hasMany(Player.self)
        }
        struct Player: Codable, FetchableRecord, PersistableRecord {
            var id: Int64
            static let team = belongsTo(Team.self)
        }
        """
      Then the ER diagram's relationships are:
        """
        Team ||--o{ Player : players
        Player }o--|| Team : team
        """
