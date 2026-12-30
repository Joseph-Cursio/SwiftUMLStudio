# Living documentation of the arrows `swiftumlbridge deps --modules` draws, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A dependency graph draws which modules import which
  swiftumlbridge deps --modules draws an arrow for each import. Without --package nothing says which module a file is in,
  so it is taken to be the one named like the folder that the file is in.

  Rule: An import is an arrow from the file's folder to what it names

    Scenario: The project's modules and the system's both have arrows
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import Net
        """
      And the Swift file "Sources/Net/Client.swift":
        """swift
        import Foundation
        """
      Then the dependencies between modules are:
        | from | to         |
        | App  | Net        |
        | Net  | Foundation |

    Scenario: A name can be left out
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import Foundation
        import Net
        """
      And the configuration:
        """yaml
        elements:
          exclude: [Foundation]
        """
      Then the dependencies between modules are:
        | from | to  |
        | App  | Net |

    # On this project's own sources, one pair has 47 arrows.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374
    @undecided
    Scenario: Each file that imports a module has an arrow of its own
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import Net
        """
      And the Swift file "Sources/App/Start.swift":
        """swift
        import Net
        """
      Then the dependencies between modules are:
        | from | to  |
        | App  | Net |
        | App  | Net |

    # Today the arrow is to a module called Foundation.Date, which leaving out Foundation doesn't leave out.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374
    @wip
    Scenario: An import of one thing is an import of its module
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import struct Foundation.Date
        """
      Then the dependencies between modules are:
        | from | to         |
        | App  | Foundation |

  Rule: Modules that import each other in a circle are marked

    Scenario: The three modules of a circle are marked, and one that leads into it isn't
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import Net
        """
      And the Swift file "Sources/Net/Client.swift":
        """swift
        import Store
        """
      And the Swift file "Sources/Store/Disk.swift":
        """swift
        import Model
        """
      And the Swift file "Sources/Model/Item.swift":
        """swift
        import Net
        """
      Then the modules on a cycle are "Model, Net, Store"

    Scenario: An import one way isn't a circle
      Given the Swift file "Sources/App/Main.swift":
        """swift
        import Net
        """
      Then no modules are on a cycle

  # A class diagram takes the folder after Sources for the module.
  Rule: Folders in a module hide a circle, and make one up

    # Net and Store import each other, but Net's file is in the folder Http.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374
    @undecided
    Scenario: A circle that isn't found
      Given the Swift file "Sources/Net/Http/Client.swift":
        """swift
        import Store
        """
      And the Swift file "Sources/Store/Disk.swift":
        """swift
        import Net
        """
      Then the dependencies between modules are:
        | from  | to    |
        | Http  | Store |
        | Store | Net   |
      And no modules are on a cycle

    # The file is in App, and imports another module called Networking, like the folder it is in. Should the folder after
    # Sources be taken for the module, when there is one?
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/374
    @undecided
    Scenario: A circle that isn't there is marked
      Given the Swift file "Sources/App/Networking/Client.swift":
        """swift
        import Networking
        """
      Then the modules on a cycle are "Networking"
