import Foundation
@testable import SwiftUMLBridgeFramework
import Testing

/// What a file left out of a package's diagram imports still decides which types the others mean
/// (#343).
@Suite("Package mode — imports of files that are left out")
struct PackageLeftOutImportsTests {
    /// The Mermaid lines of `package`'s relationships, without the files `excluded` matches.
    private func edges(of package: TemporaryPackage, excluding excluded: [String]) -> Set<String> {
        let chosen = package.description().choosingSources(
            honoring: FileOptions(exclude: excluded), packageRoot: package.root, in: package.root.path
        )
        var configuration = Configuration.default
        configuration.format = .mermaid
        let text = ClassDiagramGenerator().generateScript(
            forPackage: chosen, packageRoot: package.root, with: configuration
        ).text
        return Set(text.components(separatedBy: "\n").filter { $0.contains("<|") || $0.contains("<..") })
    }

    @Test("A left-out file that re-exports a module")
    func reexport() throws {
        let package = try TemporaryPackage([
            (name: "Core", files: [(name: "Model.swift", source: "open class Model {}\npublic protocol Proto {}")]),
            (name: "Umbrella", files: [(name: "Exports.swift", source: "@_exported import Core")]),
            (name: "App", files: [
                (name: "Main.swift", source: "import Umbrella\nclass Main: Model {}\nstruct Uses: Proto {}"),
                (name: "More.swift", source: "import Umbrella\nextension Model { func more() {} }"),
            ]),
        ])
        defer { package.remove() }

        let whole = edges(of: package, excluding: [])
        #expect(whole.count == 3, "\(whole)")
        #expect(edges(of: package, excluding: ["Sources/Umbrella/Exports.swift"]) == whole)
    }

    @Test("A left-out file that imports the module of an extension")
    func memberImport() throws {
        let package = try TemporaryPackage([
            (name: "Base", files: [(name: "Outer.swift", source: "public struct Outer {}")]),
            (name: "Ext", files: [
                (name: "Inner.swift", source: "import Base\nextension Outer { open class Inner {} }"),
            ]),
            (name: "App", files: [
                (name: "Imports.swift", source: "import Ext"),
                (name: "User.swift", source: "import Base\nclass User: Outer.Inner {}"),
            ]),
        ])
        defer { package.remove() }

        let whole = edges(of: package, excluding: [])
        #expect(whole.contains { $0.contains("User") }, "\(whole)")
        #expect(edges(of: package, excluding: ["Sources/App/Imports.swift"]) == whole)
    }

    @Test("The types of a left-out file aren't drawn")
    func typesLeftOut() throws {
        let package = try TemporaryPackage([
            (name: "App", files: [(name: "A.swift", source: "class A {}"), (name: "B.swift", source: "class B: A {}")]),
        ])
        defer { package.remove() }
        let chosen = package.description().choosingSources(
            honoring: FileOptions(exclude: ["**/A.swift"]), packageRoot: package.root, in: package.root.path
        )
        let items = SyntaxStructure.declarations(inPackage: chosen, packageRoot: package.root, sdkPath: nil)
        #expect(items.map(\.name) == ["B"])
    }
}
