/// The files `ModuleFolderChoiceTests.amongSeveral` draws.
extension ModuleFolderChoiceTests {
    static let layouts: [Layout] = [
        Layout(
            label: "a type an extension of the target adds",
            files: [
                ("r/Sources/Kit/API.swift", "public enum API {}"),
                ("r/Sources/Kit/Document.swift", "extension API { public class Document {} }"),
                ("r/Sources/Kit30/API.swift", "public enum API {}"),
                ("r/Sources/Kit30/Document.swift", "extension API { public class Document {} }"),
                ("r/Sources/Compat/Old.swift", "import Kit30\nclass Sub: Kit30.API.Document {}"),
            ],
            edges: ["Sub -> r/Sources/Kit30/Document.swift Document"]
        ),
        Layout(
            label: "the tested module's type, not one in a test folder of its name",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Tests/ModA/Foo.swift", "import ModA\nclass Foo {}"),
                ("r/Tests/ModA/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
            ],
            edges: ["Sub -> r/Sources/ModA/Foo.swift Foo"]
        ),
        Layout(
            label: "the package's own target before a nearer fixture's",
            files: [
                ("r/Tests/ModATests/Fixtures/Demo/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Tests/ModATests/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
            ],
            packages: ["r", "r/Tests/ModATests/Fixtures/Demo"],
            edges: ["Sub -> r/Sources/ModA/Foo.swift Foo"]
        ),
        Layout(
            label: "the nearer of two packages' targets, from a file in neither",
            files: [
                ("one/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("two/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("two/Examples/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
            ],
            packages: ["one", "two"],
            edges: ["Sub -> two/Sources/ModA/Foo.swift Foo"]
        ),
        Layout(
            label: "not a member a module that is not imported adds",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModA/Row.swift", "class Row {}"),
                ("r/Sources/ModA/Sub.swift", "extension ModA.Foo { class Sub: Row {} }"),
                ("r/Sources/ModC/Row.swift", "import ModA\nextension Foo { public class Row {} }"),
            ],
            edges: ["Sub -> r/Sources/ModA/Row.swift Row"]
        ),
        Layout(
            label: "not a member of another module's type, in an extension of an alias",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModC/Foo.swift", "public class Foo { public class Base {} }"),
                ("r/Sources/ModB/Base.swift", "class Base {}"),
                ("r/Sources/ModB/Alias.swift", """
                    import ModA
                    typealias FA = ModA.Foo
                    extension FA { class Sub: Base {} }
                    """),
            ],
            edges: ["Sub -> r/Sources/ModB/Base.swift Base"]
        ),
        Layout(
            label: "a member of the writer's module beside one whose extension finds no type",
            files: [
                ("r/Sources/ModA/Foo.swift", "class Foo {}"),
                ("r/Sources/ModA/Member.swift", "extension ModA.Foo { class Member {} }"),
                ("r/Sources/ModA/Sub.swift", "class Sub: ModA.Foo.Member {}"),
                ("co/Sources/ModC/Member.swift", "import ModA\nextension ModA.Foo { public class Member {} }"),
            ],
            packages: ["r", "co"],
            edges: ["Sub -> r/Sources/ModA/Member.swift Member"]
        ),
        Layout(
            label: "a member whose extension's file imports the module through another",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModB/Member.swift", "import Umbrella\nextension ModA.Foo { class Member {} }"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nextension ModA.Foo { class Sub: Member {} }"),
            ],
            edges: ["Sub -> r/Sources/ModB/Member.swift Member"]
        ),
        Layout(
            label: "a member whose writer's file imports the module through another",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModB/Member.swift", "import ModA\nextension ModA.Foo { class Member {} }"),
                ("r/Sources/ModB/Sub.swift", "import Umbrella\nextension ModA.Foo { class Sub: Member {} }"),
            ],
            edges: ["Sub -> r/Sources/ModB/Member.swift Member"]
        ),
        Layout(
            label: "a member of the type, in an extension of an alias of it",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModC/Base.swift", "class Base {}"),
                ("r/Sources/ModB/Alias.swift", """
                    import ModA
                    typealias FA = ModA.Foo
                    extension ModA.Foo { class Base {} }
                    extension FA { class Sub: Base {} }
                    """),
            ],
            edges: ["Sub -> r/Sources/ModB/Alias.swift Base"]
        ),
        Layout(
            label: "not a member internal to the type's module, in an extension of an alias of it",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo { class Base {} }"),
                ("r/Sources/ModB/Alias.swift", """
                    import ModA
                    typealias FA = ModA.Foo
                    class Base {}
                    extension FA { class Sub: Base {} }
                    """),
            ],
            edges: ["Sub -> r/Sources/ModB/Alias.swift Base"]
        ),
        Layout(
            label: "not a member of an outside type, in a type named like a folder",
            files: [
                ("r/Sources/Logger/Sink.swift", "public struct Sink {}"),
                ("r/Sources/App/OS.swift", "import OSLog\nextension Logger { class Handler {} }"),
                ("r/Sources/App/Own.swift", "class Handler {}\nprivate enum Logger { final class Sub: Handler {} }"),
            ],
            edges: ["Sub -> r/Sources/App/Own.swift Handler"]
        ),
        Layout(
            label: "the writer's module's member before one internal to the type's",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModA/Member.swift", "extension ModA.Foo { class Member {} }"),
                ("r/Sources/App/Member.swift", "import Umbrella\nextension ModA.Foo { class Member {} }"),
                ("r/Sources/App/Sub.swift", "import ModA\nextension ModA.Foo { class Sub: Member {} }"),
            ],
            edges: ["Sub -> r/Sources/App/Member.swift Member"]
        ),
        Layout(
            label: "not an example package's target, where the package has one that declares no such type",
            files: [
                ("r/Sources/ModA/Exports.swift", "@_exported import Core"),
                ("r/Sources/Core/Foo.swift", "open class Foo {}"),
                ("r/Sources/App/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
                ("r/Examples/Old/Sources/ModA/Foo.swift", "public class Foo {}"),
            ],
            packages: ["r", "r/Examples/Old"],
            edges: []
        ),
        Layout(
            label: "an extension of the type, from a file that finds no type",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/App/Extension.swift", "import ModA\nextension ModA.Foo { func added() {} }"),
                ("r/Sources/App/Sub.swift", "import Umbrella\nclass Sub: ModA.Foo {}"),
            ],
            edges: ["Sub -> r/Sources/App/Extension.swift Foo"]
        ),
        Layout(
            label: "not a type in a sample of the target's documentation",
            files: [
                ("r/Sources/ModA/ModA.docc/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
            ],
            edges: []
        ),
        Layout(
            label: "not a plugin's type, in the target whose folder has the plugin's name",
            files: [
                ("r/Sources/ModA/Sub.swift", "class Sub: ModA.Foo {}"),
                ("r/Plugins/ModA/Foo.swift", "public class Foo {}"),
            ],
            edges: []
        ),
        Layout(
            label: "not a member that a module the file does not import adds",
            files: [
                ("r/Sources/ModA/Foo.swift", "public class Foo {}"),
                ("r/Sources/ModC/Added.swift", "import ModA\nextension Foo { public class Added {} }"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Foo.Added {}"),
            ],
            edges: []
        ),
        Layout(
            label: "no type through a module's alias",
            files: [
                ("r/Sources/ModA/Foo.swift", "public enum Kit { open class Foo {}\npublic typealias Named = Foo }"),
                ("r/Sources/ModA/Other.swift", "class Foo {}"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Kit.Named {}"),
            ],
            edges: []
        ),
        Layout(
            label: "the type through an alias of the writer's own target",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModB/Extension.swift", "import ModA\nextension ModA.Foo {}"),
                ("r/Sources/ModB/Alias.swift", "import ModA\nenum Kit { typealias FA = ModA.Foo }"),
                ("r/Sources/ModB/Sub.swift", "class Sub: Kit.FA {}"),
            ],
            edges: ["Sub -> r/Sources/ModA/Foo.swift Foo"]
        ),
        Layout(
            label: "no type through an alias inside a type, which may inherit another",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Base { open class Item {} }\nopen class Foo {}"),
                ("r/Sources/ModB/Alias.swift", "import ModA\ntypealias Item = ModA.Foo"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Kit: ModA.Base { class Sub: Item {} }"),
            ],
            edges: []
        ),
        Layout(
            label: "no type inside a type that may inherit one named for the module",
            files: [
                ("r/Sources/Net/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModA/Base.swift", "open class Base { public enum Net { open class Foo {} } }"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nimport Net\nclass Kit: ModA.Base { class Sub: Net.Foo {} }"),
            ],
            edges: []
        ),
        Layout(
            label: "a type outside any type, though another has one named for the module",
            files: [
                ("r/Sources/Net/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModA/Base.swift", "open class Base { public enum Net { open class Foo {} } }"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nimport Net\nclass Sub: Net.Foo {}"),
            ],
            edges: ["Sub -> r/Sources/Net/Foo.swift Foo"]
        ),
        Layout(
            label: "the module's own nested type before a private one the writer's file adds",
            files: [
                ("r/Sources/ModA/Bar.swift", "open class Bar { open class Item {} }"),
                ("r/Sources/ModB/Sub.swift", """
                    import ModA
                    extension Bar { private class Item {} }
                    class Sub: ModA.Bar.Item {}
                    """),
            ],
            edges: ["Sub -> r/Sources/ModA/Bar.swift Item"]
        ),
        Layout(
            label: "no part of a composition that another target's alias names",
            files: [
                ("r/Sources/ModA/Style.swift", "public protocol Style {}\npublic protocol Other {}"),
                ("r/Sources/ModC/Both.swift", "import ModA\ntypealias Both = ModA.Style & ModA.Other"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nimport Outside\nstruct Sub: Both {}"),
            ],
            edges: []
        ),
        Layout(
            label: "no type through another target's internal alias, outside any type",
            files: [
                ("r/Sources/ModA/Style.swift", "public protocol Style {}"),
                ("r/Sources/ModC/Main.swift", "import ModA\ntypealias Main = ModA.Style"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nimport Outside\nstruct Sub: Main {}"),
            ],
            edges: []
        ),
        Layout(
            label: "not a member that the writer's target adds to a third module's type",
            files: [
                ("one/Sources/Core/Foo.swift", "open class Foo {}"),
                ("two/Sources/ModC/Foo.swift", "open class Base { open class Item {} }\nopen class Foo: Base {}"),
                ("two/Sources/ModB/Added.swift", "import Core\nextension Foo { class Item {} }"),
                ("two/Sources/ModB/Sub.swift", "import ModC\nclass Sub: ModC.Foo.Item {}\nextension ModC.Foo.Item {}"),
            ],
            packages: ["one", "two"],
            edges: ["Sub -> two/Sources/ModB/Sub.swift Item"]
        ),
        Layout(
            label: "not another package's type that only that package sees",
            files: [
                ("one/Sources/ModA/Foo.swift", "open class Foo { package class Item {} }"),
                ("two/Sources/ModB/Sub.swift", """
                    import ModA
                    extension Foo { class Item {} }
                    class Sub: ModA.Foo.Item {}
                    """),
            ],
            packages: ["one", "two"],
            edges: []
        ),
        Layout(
            label: "no type for an alias, of a type outside the project, that goes by the whole name",
            files: [
                ("r/Sources/Logger/Handler.swift", "public class Handler {}"),
                ("r/Sources/Logger/OS.swift", """
                    import Foundation
                    import OSLog
                    extension Logger { typealias Handler = NSObject }
                    """),
                ("r/Sources/Logger/Sub.swift", "import OSLog\nclass Sub: Logger.Handler {}"),
            ],
            edges: []
        ),
        Layout(
            label: "not a member that the module adds to a third module's type",
            files: [
                ("r/Sources/Core/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModA/Added.swift", "@_exported import Core\nextension Foo { open class Item {} }"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Foo.Item {}"),
            ],
            edges: []
        ),
        Layout(
            label: "no type through an alias whose name may start at a module",
            files: [
                ("r/Sources/ModC/Foo.swift", "open class Foo {}"),
                ("r/Sources/Logger/Handler.swift", "open class Handler {}"),
                ("r/Sources/App/OS.swift", """
                    import OSLog
                    import ModC
                    extension Logger { typealias Handler = ModC.Foo }
                    """),
                ("r/Sources/App/Sub.swift", """
                    import Logger
                    class Sub: Logger.Handler {}
                    extension Logger.Handler {}
                    """),
            ],
            edges: ["Sub -> r/Sources/App/Sub.swift Handler"]
        ),
        Layout(
            label: "a file whose path is spelled another way",
            files: [
                ("./r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nclass Sub: ModA.Foo {}"),
            ],
            edges: ["Sub -> ./r/Sources/ModA/Foo.swift Foo"]
        ),
        Layout(
            label: "no type through another target's alias",
            files: [
                ("r/Sources/ModA/Style.swift", "public protocol Style {}\npublic protocol Other {}"),
                ("r/Sources/ModA/Main.swift", "public typealias Main = ModA.Style"),
                ("r/Sources/ModB/Sub.swift", "import ModA\nenum Theme { struct Sub: Main {} }"),
                ("r/Sources/ModC/Theme.swift", "import ModA\nenum Theme { typealias Main = ModA.Other }"),
            ],
            edges: []
        ),
        Layout(
            label: "no type through an alias of an alias",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}\npublic typealias Named = Foo"),
                ("r/Sources/ModB/Sub.swift", "import ModA\ntypealias FA = ModA.Named\nclass Sub: FA {}"),
            ],
            edges: []
        ),
        Layout(
            label: "an extension of an alias, from a file that finds no type",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModB/Extension.swift", "import ModA\ntypealias FA = ModA.Foo\nextension FA {}"),
                ("r/Sources/ModB/Sub.swift", "import Umbrella\nclass Sub: ModA.Foo {}"),
            ],
            edges: ["Sub -> r/Sources/ModB/Extension.swift FA"]
        ),
        Layout(
            label: "not another file's extension of an alias of the same name",
            files: [
                ("r/Sources/ModA/Foo.swift", "open class Foo {}"),
                ("r/Sources/ModB/Extension.swift", "import ModA\ntypealias Base = ModA.Foo\nextension Base {}"),
                ("r/Sources/ModC/Sub.swift", "import Foundation\ntypealias Base = NSObject\nclass Sub: Base {}"),
            ],
            edges: []
        ),
    ]
}
