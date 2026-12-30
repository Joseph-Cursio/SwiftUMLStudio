# Living documentation of the diagram `swiftumlbridge component` draws, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A component diagram draws the targets of a package
  swiftumlbridge component --package reads a Package.swift with `swift package describe`, and draws a box for each
  target but the tests, the public types that it offers in it, and an arrow to each target that it depends on.
  --include-test-targets draws the tests too, which isn't shown here.

  Rule: Each target but the tests is a component, and an arrow goes to each it depends on

    Scenario: An app and a library are drawn, and their tests are left out
      Given the Swift file "Package.swift":
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(name: "Shop", targets: [
            .executableTarget(name: "App", dependencies: ["Net"]),
            .target(name: "Net"),
            .testTarget(name: "NetTests", dependencies: ["Net"]),
        ])
        """
      And the Swift file "Sources/App/Main.swift":
        """swift
        @main struct Main { static func main() {} }
        """
      And the Swift file "Sources/Net/Client.swift":
        """swift
        public protocol Loading {}
        public struct Client: Loading {}
        struct Cache {}
        """
      And the Swift file "Tests/NetTests/ClientTests.swift":
        """swift
        public struct ClientTests {}
        """
      Then the components are:
        | component | kind       | provides        |
        | Net       | library    | Client, Loading |
        | App       | executable |                 |
      And the dependencies between components are:
        | from | to  |
        | App  | Net |

  Rule: A target offers the public types it declares

    # Today Text offers Client and String, which are declared elsewhere, and Kit.Options is nowhere.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/376
    @wip
    Scenario: A type that is only extended is left out, and a type in another type is there
      Given the Swift file "Package.swift":
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(name: "Shop", targets: [
            .target(name: "Net"),
            .target(name: "Text", dependencies: ["Net"]),
        ])
        """
      And the Swift file "Sources/Net/Client.swift":
        """swift
        public struct Client {}
        """
      And the Swift file "Sources/Text/Kit.swift":
        """swift
        import Net
        public enum Kit {
            public struct Options {}
        }
        public extension Client { func log() {} }
        public extension String { var isShort: Bool { count < 9 } }
        """
      Then the components are:
        | component | kind    | provides         |
        | Text      | library | Kit, Kit.Options |
        | Net       | library | Client           |
