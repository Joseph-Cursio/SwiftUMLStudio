# Living documentation of what is in the boxes of `swiftumlbridge classdiagram`, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A class diagram's boxes show the types and their members
  swiftumlbridge classdiagram draws a box for each type, with its properties, methods and cases, and a sign for who can
  use each: + for public and open, ~ for internal and package, and - for private.

  The tables list every box and what is in it, as PlantUML writes it. Mermaid's boxes have the same members.

  Rule: Each type has a box that says what kind it is

    Scenario: Each kind of type has a box, and so has an extension
      Given the Swift source:
        """swift
        struct Order {}
        class Shop {}
        enum State {}
        actor Store {}
        protocol Loading {}
        extension Order {}
        """
      Then the class diagram's boxes are:
        | type    | kind      | member |
        | Loading | protocol  |        |
        | Order   | struct    |        |
        | Shop    | class     |        |
        | State   | enum      |        |
        | Store   | actor     |        |
        | Order   | extension |        |

  Rule: A property shows its name and its type if one is written, a method its name and effects, and both who can use them

    # What a method takes and returns isn't drawn, so two overloads look alike.
    Scenario: A property has its type, and a method has async and throws but not what it returns
      Given the Swift source:
        """swift
        public struct Order {
            public let id: Int
            var total = 0
            private var note: String?
            static func make() async throws -> Order { Order(id: 1) }
        }
        """
      Then the class diagram's boxes are:
        | type  | kind   | member                      |
        | Order | struct | +id : Int                   |
        | Order | struct | ~total                      |
        | Order | struct | -note : String?             |
        | Order | struct | ~{static} make async throws |

    Scenario: The cases of an enum are drawn without the values they hold
      Given the Swift source:
        """swift
        enum State {
            case new
            case paid(Int)
        }
        """
      Then the class diagram's boxes are:
        | type  | kind | member |
        | State | enum | ~new   |
        | State | enum | ~paid  |

    # Today only the first case of a line is drawn, and nothing says that there are more.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/371
    @wip
    Scenario: Every case of a line is drawn
      Given the Swift source:
        """swift
        enum State {
            case new, paid, sent
        }
        """
      Then the class diagram's boxes are:
        | type  | kind | member |
        | State | enum | ~new   |
        | State | enum | ~paid  |
        | State | enum | ~sent  |

    # The user guide and the reference both say that a macro is drawn as a note. Nothing reads the declaration.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/372
    @wip
    Scenario: A macro is in the diagram
      Given the Swift source:
        """swift
        @freestanding(expression) public macro line() -> Int = #externalMacro(module: "Macros", type: "Line")
        """
      Then the class diagram mentions "line"

  Rule: The configuration chooses the members, by who can use them

    Scenario: What is fileprivate is left out unless the configuration lists it
      Given the Swift source:
        """swift
        struct Order {
            private var note = 0
            fileprivate var draft = 0
        }
        """
      Then the class diagram's boxes are:
        | type  | kind   | member |
        | Order | struct | -note  |

    Scenario: Only the public members of public types are drawn
      Given the Swift source:
        """swift
        public struct Order {
            public let id: Int
            let total: Int
        }
        struct Draft {
            public let id: Int
        }
        """
      And the configuration:
        """yaml
        elements:
          havingAccessLevel: [public, open]
          showMembersWithAccessLevel: [public, open]
        """
      Then the class diagram's boxes are:
        | type  | kind   | member    |
        | Order | struct | +id : Int |

    # Today the extension's box has all three, so a diagram of a public API shows what is private.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373
    @wip
    Scenario: An extension's members are left out as a type's are
      Given the Swift source:
        """swift
        public struct Order {}
        extension Order {
            public func place() {}
            func check() {}
            private func log() {}
        }
        """
      And the configuration:
        """yaml
        elements:
          havingAccessLevel: [public, open]
          showMembersWithAccessLevel: [public, open]
        """
      Then the class diagram's boxes are:
        | type  | kind      | member |
        | Order | struct    |        |
        | Order | extension | +place |

    # Today each is marked ~, and in a diagram of only what is public the boxes of the protocol and the enum are empty.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373
    @wip
    Scenario: What a public protocol, enum or extension holds is public without saying so
      Given the Swift source:
        """swift
        public protocol Loading { func load() }
        public enum State { case new }
        public extension String { func trim() {} }
        """
      Then the class diagram's boxes are:
        | type    | kind      | member |
        | Loading | protocol  | +load  |
        | State   | enum      | +new   |
        | String  | extension | +trim  |
