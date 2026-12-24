# Living documentation of the relationships `swiftumlbridge classdiagram` draws, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A class diagram draws how types inherit, conform and extend
  swiftumlbridge classdiagram draws a box for each type and extension, and an arrow for each relationship between them.
  This is how its PlantUML and Mermaid text writes them, with the supertype, extended type or outer type first:

    Animal <|-- Dog : inherits         Dog's superclass is Animal
    Pet <|.. Cat : conforms to         Cat conforms to Pet, a protocol in the source
    String -- Suit : inherits          Suit is an enum with raw type String
    Cat <.. Cat0 : ext                 Cat0 is the box of an extension of Cat
    Outer +-- Outer.Inner              Inner is nested in Outer (not in Mermaid)

  The diagram is made from the source as it is written, without compiling it, so it goes by the names in it.

  Rule: A type gets an arrow from each of its supertypes

    Scenario: A superclass and a protocol
      Given the Swift source:
        """swift
        class Animal {}
        protocol Pet {}
        class Dog: Animal, Pet {}
        """
      Then the class diagram's relationships are:
        """
        Animal <|-- Dog : inherits
        Pet <|.. Dog : conforms to
        """

    Scenario: Any kind of type can conform to a protocol
      Given the Swift source:
        """swift
        protocol Pet {}
        protocol TamePet: Pet {}
        struct Cat: Pet {}
        enum Fish: Pet { case guppy, tetra }
        actor Parrot: Pet {}
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. TamePet : conforms to
        Pet <|.. Cat : conforms to
        Pet <|.. Fish : conforms to
        Pet <|.. Parrot : conforms to
        """

    # The diagram doesn't work out whether such a type is a class or a protocol, even where Swift allows only a protocol.
    # The arrow is that of the type that names it: <|-- for a class or struct, <|.. for a protocol, -- for an enum or
    # actor.
    Scenario: A supertype the source doesn't declare is drawn as inherited
      Given the Swift source:
        """swift
        protocol Named: Sendable {}
        class HomeView: UIView {}
        struct User: Codable {}
        enum Role: Codable { case admin, guest }
        actor Cache: Sendable {}
        """
      Then the class diagram's relationships are:
        """
        Sendable <|.. Named : inherits
        UIView <|-- HomeView : inherits
        Codable <|-- User : inherits
        Codable -- Role : inherits
        Sendable -- Cache : inherits
        """

    Scenario: An enum's raw type is drawn as inherited too
      Given the Swift source:
        """swift
        enum Suit: String { case hearts, spades }
        """
      Then the class diagram's relationships are:
        """
        String -- Suit : inherits
        """

    Scenario: Each part of a composition is a supertype
      Given the Swift source:
        """swift
        protocol Named {}
        protocol Aged {}
        struct User: Named & Aged {}
        """
      Then the class diagram's relationships are:
        """
        Named <|.. User : conforms to
        Aged <|.. User : conforms to
        """

    Scenario: A generic superclass is drawn without its arguments
      Given the Swift source:
        """swift
        class Box<Content> {}
        class IntBox: Box<Int> {}
        class HomeController: UIHostingController<HomeView> {}
        """
      Then the class diagram's relationships are:
        """
        Box <|-- IntBox : inherits
        UIHostingController <|-- HomeController : inherits
        """

    Scenario: An attribute isn't part of the supertype's name
      Given the Swift source:
        """swift
        final class Cache: @unchecked Sendable {}
        """
      Then the class diagram's relationships are:
        """
        Sendable <|-- Cache : inherits
        """

    Scenario: A suppressed conformance is not a supertype
      Given the Swift source:
        """swift
        struct Token: ~Copyable {}
        """
      Then the class diagram has no relationships

    Scenario: @Observable and @Model add the conformances they expand to
      Given the Swift source:
        """swift
        @Observable final class Settings {}
        @Model final class Trip {}
        """
      Then the class diagram's relationships are:
        """
        Observable <|-- Settings : inherits
        Observable <|-- Trip : inherits
        PersistentModel <|-- Trip : inherits
        """

    Scenario: Using a type isn't a relationship
      Given the Swift source:
        """swift
        protocol Pet {}
        class Dog {}
        struct Owner<Favorite: Pet> {
            let dog: Dog
            var pets: [any Pet]
            func walk(_ dog: Dog) {}
        }
        """
      Then the class diagram has no relationships

  Rule: An arrow goes to the type the name means where it is written

    Scenario: The protocol is in another file
      Given the Swift file "Cat.swift":
        """swift
        struct Cat: Pet {}
        """
      And the Swift file "Pet.swift":
        """swift
        protocol Pet {}
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        """

    Scenario: A nested type comes before a top-level one with the same name
      Given the Swift source:
        """swift
        class Screen {}
        class Main: Screen {}
        enum Settings {
            class Screen {}
            class Privacy: Screen {}
        }
        """
      Then the Mermaid class diagram's relationships are:
        """
        Screen <|-- Main : inherits
        Settings.Screen <|-- Settings.Privacy : inherits
        """

    Scenario: A typealias is followed to the type it stands for
      Given the Swift source:
        """swift
        protocol Pet {}
        typealias Companion = Pet
        typealias Saved = Codable
        struct Cat: Companion, Saved {}
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        Codable <|-- Cat : inherits
        """

    # Today there is one arrow, "Person <|-- User : inherits", from a node that is no type in the source. The reference
    # lists it as a name the diagram doesn't follow.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/327
    @wip
    Scenario: A typealias of a composition is followed to each part
      Given the Swift source:
        """swift
        protocol Named {}
        protocol Aged {}
        typealias Person = Named & Aged
        struct User: Person {}
        """
      Then the class diagram's relationships are:
        """
        Named <|.. User : conforms to
        Aged <|.. User : conforms to
        """

    # The defaults don't draw fileprivate types. A protocol in a file that isn't read is one the source doesn't declare.
    Scenario: A protocol that is read but not drawn is still conformed to
      Given the Swift source:
        """swift
        fileprivate protocol Pet {}
        struct Cat: Pet {}
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        """

  Rule: An extension has a box of its own, with an arrow from the type it extends

    # A second box for a name is numbered, here Cat0. The number goes up through the whole diagram, whatever the name.
    Scenario: Extensions that only add members
      Given the Swift source:
        """swift
        struct Cat {}
        struct Dog {}
        extension Cat { func purr() {} }
        extension Dog { func bark() {} }
        extension Dog { func fetch() {} }
        """
      Then the class diagram's relationships are:
        """
        Cat <.. Cat0 : ext
        Dog <.. Dog1 : ext
        Dog <.. Dog2 : ext
        """

    # A supertype the source doesn't declare gets the extension's own arrow.
    Scenario: A conformance an extension adds is drawn from the extension's box
      Given the Swift source:
        """swift
        protocol Pet {}
        struct Cat {}
        extension Cat: Pet, Codable {}
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat0 : conforms to
        Codable <.. Cat0 : inherits
        Cat <.. Cat0 : ext
        """

    Scenario: An extension of a type the source doesn't declare has no type to point to
      Given the Swift source:
        """swift
        protocol Pet {}
        extension String: Pet {}
        extension Array { func shuffleTwice() {} }
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. String : conforms to
        """

    Scenario: An extension of a generic type with given arguments extends that type
      Given the Swift source:
        """swift
        struct Box<Content> {}
        extension Box<Int> { func sum() {} }
        extension Box where Content == String { func join() {} }
        """
      Then the class diagram's relationships are:
        """
        Box <.. Box0 : ext
        Box <.. Box1 : ext
        """

    Scenario: An extension of a typealias extends the type it stands for
      Given the Swift source:
        """swift
        struct Cat {}
        typealias Kitty = Cat
        extension Kitty { func purr() {} }
        """
      Then the class diagram's relationships are:
        """
        Cat <.. Kitty : ext
        """

  Rule: Extensions can be merged into their types, or left out

    # The setting is the same as --merge-extensions. Extensions of a type the source doesn't declare, such as String,
    # merge into the first of them, which stays an extension.
    Scenario: A merged extension's conformances are drawn from its type
      Given the Swift source:
        """swift
        protocol Pet {}
        struct Cat {}
        extension Cat: Pet {}
        extension Cat: Codable {}
        """
      And the configuration:
        """yaml
        elements:
          showExtensions: merged
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        Codable <|-- Cat : inherits
        """

    # Such as one under #if DEBUG and one under #else: the diagram reads both.
    Scenario: A conformance two merged extensions add is drawn once
      Given the Swift source:
        """swift
        protocol Pet {}
        struct Cat {}
        #if DEBUG
        extension Cat: Pet { func log() {} }
        #else
        extension Cat: Pet {}
        #endif
        """
      And the configuration:
        """yaml
        elements:
          showExtensions: merged
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        """

    # The setting is the same as --hide-extensions.
    Scenario: A conformance a left-out extension adds is left out with it
      Given the Swift source:
        """swift
        protocol Pet {}
        struct Cat: Pet {}
        struct Dog {}
        extension Dog: Pet {}
        """
      And the configuration:
        """yaml
        elements:
          showExtensions: none
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat : conforms to
        """

  Rule: PlantUML also joins a nested type to the type around it

    Scenario: Nested types
      Given the Swift source:
        """swift
        struct Outer {
            struct Inner {
                enum Deep { case one }
            }
        }
        """
      Then the PlantUML class diagram's relationships are:
        """
        Outer +-- Outer.Inner
        Outer.Inner +-- Outer.Inner.Deep
        """
      And the Mermaid class diagram's relationships are:
        """
        """

    Scenario: A type nested in an extension hangs off the extension's box
      Given the Swift source:
        """swift
        struct Outer {}
        extension Outer {
            struct Inner {}
        }
        """
      Then the PlantUML class diagram's relationships are:
        """
        Outer0 +-- Outer.Inner
        Outer <.. Outer0 : ext
        """

    Scenario: A type nested in a merged extension hangs off the type
      Given the Swift source:
        """swift
        struct Outer {}
        extension Outer {
            struct Inner {}
        }
        """
      And the configuration:
        """yaml
        elements:
          showExtensions: merged
        """
      Then the PlantUML class diagram's relationships are:
        """
        Outer +-- Outer.Inner
        """

    Scenario: A type nested in a left-out extension is still drawn
      Given the Swift source:
        """swift
        struct Outer {}
        extension Outer {
            struct Inner {}
        }
        """
      And the configuration:
        """yaml
        elements:
          showExtensions: none
        """
      Then the PlantUML class diagram's relationships are:
        """
        Outer +-- Outer.Inner
        """

  Rule: The configuration can leave out, rename and style relationships

    # One list counts for both: a name under inheritance.exclude hides a conformance too, and the other way round.
    Scenario: Supertypes can be left out by name or pattern
      Given the Swift source:
        """swift
        protocol Pet {}
        class Animal {}
        class Dog: Animal, Pet, Codable, Hashable {}
        """
      And the configuration:
        """yaml
        relationships:
          inheritance:
            label: inherits
            exclude: [Pet, "Cod*"]
          realize:
            label: conforms to
            exclude: [Animal]
        """
      Then the class diagram's relationships are:
        """
        Hashable <|-- Dog : inherits
        """

    Scenario: Leaving out an extension's arrow keeps its conformances
      Given the Swift source:
        """swift
        protocol Pet {}
        struct Cat {}
        struct Dog {}
        extension Cat: Pet {}
        extension Dog: Pet {}
        """
      And the configuration:
        """yaml
        relationships:
          inheritance:
            label: inherits
          realize:
            label: conforms to
          dependency:
            exclude: [Cat]
        """
      Then the class diagram's relationships are:
        """
        Pet <|.. Cat0 : conforms to
        Pet <|.. Dog1 : conforms to
        Dog <.. Dog1 : ext
        """

    # A relationships setting replaces the default labels, except ext.
    Scenario: A label that isn't given is left off
      Given the Swift source:
        """swift
        protocol Pet {}
        class Animal {}
        class Dog: Animal, Pet {}
        extension Dog { func bark() {} }
        """
      And the configuration:
        """yaml
        relationships:
          inheritance:
            label: is a
        """
      Then the class diagram's relationships are:
        """
        Animal <|-- Dog : is a
        Pet <|.. Dog
        Dog <.. Dog0 : ext
        """

    Scenario: Only PlantUML has styles
      Given the Swift source:
        """swift
        class Animal {}
        class Dog: Animal {}
        """
      And the configuration:
        """yaml
        relationships:
          inheritance:
            label: inherits
            style:
              lineStyle: dashed
              lineColor: Red
              textColor: Blue
        """
      Then the PlantUML class diagram's relationships are:
        """
        Animal <|-- Dog #line:red;line.dashed;text:blue : inherits
        """
      And the Mermaid class diagram's relationships are:
        """
        Animal <|-- Dog : inherits
        """
