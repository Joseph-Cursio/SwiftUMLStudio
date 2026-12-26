# Living documentation of the files `swiftumlbridge classdiagram` reads, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: Paths, includes and excludes choose the files of a class diagram
  swiftumlbridge classdiagram Sources Tests reads the Swift files in both folders. files.include and files.exclude in
  the configuration choose among them, and --exclude on the command line stands in for files.exclude. Only classdiagram
  does this: the other commands read every file in their paths. With --package, classdiagram reads the files of the
  package's targets, and today none of these change that (https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/343).

  Paths and patterns start at the working directory, unless they start with / or ~. Includes choose only among the files
  in the working directory. A pattern can have wildcards:

    Main*.swift       * is anything within one name
    Sources/**        ** is anything, over any number of folders
    Main?.swift       ? is one character
    {App,Core}        one pattern with App and one with Core

  # Links, and folders that macOS shows as one file, such as a playground, are skipped unless they are one of the paths.
  Rule: Without a configuration, a path is read with the folders in it

    Background:
      Given the files:
        | file                         |
        | Package.swift                |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |
        | Sources/App/notes.txt        |
        | Sources/AppKit/Window.swift  |
        | Tests/MainTests.swift        |

    Scenario: No path is the whole working directory
      Then the files read are:
        | file                         |
        | Package.swift                |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |
        | Sources/AppKit/Window.swift  |
        | Tests/MainTests.swift        |

    Scenario: A folder
      Then the files read from "Sources/App" are:
        | file                         |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |

    Scenario: Several paths, one of them a file
      Then the files read from "Sources/App/Main.swift Tests" are:
        | file                   |
        | Sources/App/Main.swift |
        | Tests/MainTests.swift  |

    # Today it is read once for each path, and the diagram has its types twice.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/343
    @wip
    Scenario: A file that is in two paths is read once
      Then the files read from "Sources/App Sources/App/Main.swift" are:
        | file                         |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |

    # Today it is taken for a file, and the diagram is empty, where the command should say that there are no files.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/343
    @wip
    Scenario: A path to nothing has no files
      Then no files are read from "Sources/Missing"

    # In a folder, only files that end in .swift are read.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/343
    @undecided
    Scenario: A file that is named is read as Swift, whatever it is called
      Then the files read from "Sources/App/notes.txt" are:
        | file                  |
        | Sources/App/notes.txt |

  Rule: A hidden file or folder is read only if it is one of the paths

    Scenario: The .build folder
      Given the files:
        | file                  |
        | Sources/Main.swift    |
        | Sources/.Draft.swift  |
        | .build/Derived.swift  |
      Then the files read are:
        | file               |
        | Sources/Main.swift |
      And the files read from ".build" are:
        | file                 |
        | .build/Derived.swift |

    Scenario: An include doesn't find it
      Given the files:
        | file                 |
        | Sources/Main.swift   |
        | .build/Derived.swift |
      And the configuration:
        """yaml
        files:
          include: [.build]
        """
      Then no files are read from ".build"

  Rule: An excluded path takes away the file, or the folder with everything in it

    Background:
      Given the files:
        | file                         |
        | Sources/App.swift            |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |
        | Sources/AppKit/Window.swift  |
        | Tests/App/MainTests.swift    |

    Scenario Outline: The folder <path>, and not those whose names only start the same
      Given the configuration:
        """yaml
        files:
          exclude: ["<path>"]
        """
      Then the files read are:
        | file                        |
        | Sources/App.swift           |
        | Sources/AppKit/Window.swift |
        | Tests/App/MainTests.swift   |

      Examples:
        | path                  |
        | Sources/App           |
        | Sources/App/          |
        | ./Sources/App         |
        | Sources/AppKit/../App |

    Scenario: A file
      Given the configuration:
        """yaml
        files:
          exclude: [Sources/App/Main.swift]
        """
      Then the files read from "Sources" are:
        | file                         |
        | Sources/App.swift            |
        | Sources/App/Views/Home.swift |
        | Sources/AppKit/Window.swift  |

    Scenario: A name alone is a path in the working directory, not a folder anywhere
      Given the configuration:
        """yaml
        files:
          exclude: [App]
        """
      Then the files read from "Sources/App Tests" are:
        | file                         |
        | Sources/App/Main.swift       |
        | Sources/App/Views/Home.swift |
        | Tests/App/MainTests.swift    |

    Scenario: An excluded file is left out even if it is named
      Given the configuration:
        """yaml
        files:
          exclude: [Sources/App]
        """
      Then no files are read from "Sources/App/Main.swift"

  Rule: A pattern takes away the files whose paths it matches

    Background:
      Given the files:
        | file                      |
        | Sources/Main.swift        |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Sources/Core/Model.swift  |
        | Tests/MockModel.swift     |

    Scenario: * stays within one folder
      Given the configuration:
        """yaml
        files:
          exclude: ["Sources/*.swift", "Tests/Mock*"]
        """
      Then the files read are:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Sources/Core/Model.swift  |

    Scenario: ** goes through any number of folders, or none
      Given the configuration:
        """yaml
        files:
          exclude: ["Sources/**/M*.swift"]
        """
      Then the files read are:
        | file                   |
        | Sources/App/Home.swift |
        | Tests/MockModel.swift  |

    # In a folder outside it, such as ../Other, the pattern is ../Other/**/Mock*.swift.
    Scenario: ** in front finds a name anywhere in the working directory
      Given the configuration:
        """yaml
        files:
          exclude: ["**/Mock*.swift", "**/Core/**"]
        """
      Then the files read are:
        | file                   |
        | Sources/App/Home.swift |
        | Sources/Main.swift     |

    Scenario: ? is one character
      Given the configuration:
        """yaml
        files:
          exclude: ["Sources/M??n.swift", "Sources/App/Hom?e.swift"]
        """
      Then the files read are:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Sources/Core/Model.swift  |
        | Tests/MockModel.swift     |

    Scenario: Braces stand for one pattern each
      Given the configuration:
        """yaml
        files:
          exclude: ["Sources/{App/Mock*,Core}", "**/{Home,MockModel}.swift"]
        """
      Then the files read are:
        | file               |
        | Sources/Main.swift |

    # A path without wildcards takes the folder, and so does Sources/{App,Core}.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/343
    @undecided
    Scenario: A pattern that matches a folder leaves its files
      Given the configuration:
        """yaml
        files:
          exclude: ["**/App", "Sources/C*"]
        """
      Then the files read are:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Sources/Core/Model.swift  |
        | Sources/Main.swift        |
        | Tests/MockModel.swift     |

  Rule: Includes choose the files instead of the paths

    Background:
      Given the files:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Sources/Core/Model.swift  |
        | Tests/HomeTests.swift     |

    Scenario: The paths of the command don't count
      Given the configuration:
        """yaml
        files:
          include: [Sources/App]
        """
      Then the files read from "Tests" are:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |

    Scenario: A file that two includes match is read once
      Given the configuration:
        """yaml
        files:
          include: [Sources/App, "**/Home*.swift"]
        """
      Then the files read are:
        | file                      |
        | Sources/App/Home.swift    |
        | Sources/App/MockApi.swift |
        | Tests/HomeTests.swift     |

    Scenario: An excluded file is left out even if it is included
      Given the configuration:
        """yaml
        files:
          include: ["Sources/**"]
          exclude: ["**/Mock*.swift"]
        """
      Then the files read are:
        | file                     |
        | Sources/App/Home.swift   |
        | Sources/Core/Model.swift |

    # The command then fails with an error.
    Scenario: The filters can leave nothing
      Given the configuration:
        """yaml
        files:
          include: [Sources/App]
          exclude: [Sources]
        """
      Then no files are read from "."
