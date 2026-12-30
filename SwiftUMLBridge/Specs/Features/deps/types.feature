# Living documentation of the arrows `swiftumlbridge deps` draws between types, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A dependency graph draws which types are built on which
  swiftumlbridge deps draws an arrow from each type to those it inherits from and conforms to. It has no boxes for
  types with no arrow, and nothing about what is in a type.

  Rule: A type has an arrow to each type after its colon

    Scenario: A subclass inherits, and a struct conforms
      Given the Swift source:
        """swift
        class Animal {}
        class Dog: Animal {}
        protocol Printable {}
        struct Report: Printable, Codable {}
        """
      Then the dependencies between types are:
        | from   | to        | kind     |
        | Dog    | Animal    | inherits |
        | Report | Printable | conforms |
        | Report | Codable   | conforms |

    Scenario: A nested type goes by its whole name, and a conformance can be in an extension
      Given the Swift source:
        """swift
        struct Order {
            enum State: Hashable { case new }
        }
        extension Order: Codable {}
        """
      Then the dependencies between types are:
        | from        | to       | kind     |
        | Order.State | Hashable | conforms |
        | Order       | Codable  | conforms |

    # The class diagram of the same source says "conforms to". The docs say that in this graph a class always inherits.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/397
    @undecided
    Scenario: A class that conforms to a protocol is said to inherit from it
      Given the Swift source:
        """swift
        protocol Printable {}
        class Report: Printable {}
        """
      Then the dependencies between types are:
        | from   | to        | kind     |
        | Report | Printable | inherits |

  Rule: Using a type is not a dependency

    # Someone who asks what depends on Mailer is told nothing.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/377
    @undecided
    Scenario: A type that holds another, takes it and makes it has no arrow to it
      Given the Swift source:
        """swift
        struct Mailer {}
        struct Order {
            let mailer: Mailer
            func place(with other: Mailer) -> Mailer { Mailer() }
        }
        """
      Then there are no dependencies between types

  Rule: Types that depend on each other in a circle are marked

    # Swift refuses this code, and a circle of classes too. While only inheriting and conforming count, code that compiles
    # has no circle of types.
    Scenario: The two types of a circle are marked, and one that leads into it isn't
      Given the Swift source:
        """swift
        protocol Loading: Saving {}
        protocol Saving: Loading {}
        struct Store: Saving {}
        """
      Then the types on a cycle are "Loading, Saving"

    Scenario: A subclass and its superclass aren't a circle
      Given the Swift source:
        """swift
        class Animal {}
        class Dog: Animal {}
        """
      Then no types are on a cycle

  Rule: The configuration, like --public-only, leaves out types by who can use them

    Scenario: Only the public types have arrows
      Given the Swift source:
        """swift
        public struct Order: Codable {}
        struct Draft: Codable {}
        """
      And the configuration:
        """yaml
        elements:
          havingAccessLevel: [public, open]
        """
      Then the dependencies between types are:
        | from  | to      | kind     |
        | Order | Codable | conforms |

    # Today the arrow from Draft is drawn, as an extension is never left out.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373
    @wip
    Scenario: A conformance in an extension of a type that isn't public is left out
      Given the Swift source:
        """swift
        struct Draft {}
        extension Draft: Codable {}
        """
      And the configuration:
        """yaml
        elements:
          havingAccessLevel: [public, open]
        """
      Then there are no dependencies between types

    # Today the arrow is drawn, so the graph names a protocol that isn't public.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/373
    @wip
    Scenario: A public type has no arrow to a protocol that isn't public
      Given the Swift source:
        """swift
        public struct Report: Hidden {}
        protocol Hidden {}
        """
      And the configuration:
        """yaml
        elements:
          havingAccessLevel: [public, open]
        """
      Then there are no dependencies between types
