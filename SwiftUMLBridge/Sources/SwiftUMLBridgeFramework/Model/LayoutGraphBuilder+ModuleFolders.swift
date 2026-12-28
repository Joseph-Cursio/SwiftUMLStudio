import Foundation
import Synchronization

// MARK: - Module folders

extension LayoutGraphBuilder {
    /// A folder that a package's target seems to be in.
    struct ModuleFolder: Hashable {
        /// The module, as Swift names a target spelled like the folder.
        let name: String
        /// The paths of the folder, of the `Sources` or the like it is in, and of the package,
        /// each with its final `/`.
        let path: String
        let root: String
        let package: String
    }

    /// The modules that files read without their package seem to be in, by SwiftPM's layout: the
    /// folder right after a `Sources`, `Tests` or the like that has a `Package.swift` beside it.
    /// It is only read for a name that means nothing otherwise (`TypeLookup.typeInFolder`).
    ///
    /// Folders group files too, so these are taken for no module:
    /// - One with no `Package.swift` beside its `Sources`, as in an Xcode project, or in anything
    ///   checked out under `~/src`.
    /// - One in a `Sources` that holds a Swift file itself: that is one target's own folder.
    /// - One with a file that imports all of the module it is named for, as `Sources/Logging` in an
    ///   app that uses the package Logging, or `Tests/ModA` for the tests of ModA. A module's own
    ///   files do so with a scoped import at most: `import struct Basics.EnvironmentKey` in Basics.
    /// - One named for a module of Apple's SDKs (`DeclarationScope.sdkModules`).
    ///
    /// The files are looked for on disk, as one with no type in it, `main.swift` say, is in no
    /// diagram. The code samples in a `.docc` folder are not in the target's module,
    /// and import it. What is found is kept, in a class behind a lock, as `EnclosingTypes` is; it
    /// depends on the disk alone, so nothing recorded makes it stale.
    final class ModuleFolders: Sendable {
        private let folders = Mutex<[String: ModuleFolder?]>([:])
        private let packages = Mutex<[String: Bool]>([:])
        private let modules = Mutex<[ModuleFolder: Bool]>([:])
        private let targets = Mutex<[String: Set<String>]>([:])

        /// The folder of the target `file` seems to be in, or `nil` when nothing tells. It may
        /// only group files (`isModule(_:)`). A file given as `./Sources/ModA/Foo.swift` is in the
        /// same folder as one found in `Sources`.
        func folder(of file: String?) -> ModuleFolder? {
            guard let file else { return nil }
            if let known = folders.withLock({ $0[file] }) { return known }
            let found = findFolder(of: URL(fileURLWithPath: file).standardizedFileURL.path)
            folders.withLock { $0[file] = .some(found) }
            return found
        }

        /// By the innermost `Sources` or the like in a folder with a `Package.swift`.
        private func findFolder(of file: String) -> ModuleFolder? {
            let parts = file.split(separator: "/", omittingEmptySubsequences: false).dropLast()
            guard !parts.contains(where: { $0.hasSuffix(".docc") }) else { return nil }
            for index in parts.indices.reversed() where Self.sourceRoots.contains(String(parts[index])) {
                let path = { (count: Int) in parts[..<count].map { $0 + "/" }.joined() }
                let package = path(index)
                guard isPackage(package) else { continue }
                guard index + 1 < parts.endIndex else { return nil }
                return ModuleFolder(
                    name: Self.moduleName(of: String(parts[index + 1])), path: path(index + 2),
                    root: path(index + 1), package: package
                )
            }
            return nil
        }

        private func isPackage(_ folder: String) -> Bool {
            if let known = packages.withLock({ $0[folder] }) { return known }
            let found = FileManager.default.fileExists(atPath: folder + "Package.swift")
            packages.withLock { $0[folder] = found }
            return found
        }

        /// Whether `folder` is a module's and does not only group files.
        func isModule(_ folder: ModuleFolder) -> Bool {
            if let known = modules.withLock({ $0[folder] }) { return known }
            let found = !Scope.sdkModules.contains(folder.name)
                && !Self.contents(of: folder.root).contains { $0.hasSuffix(".swift") }
                && !Self.importsItself(folder)
            modules.withLock { $0[folder] = found }
            return found
        }

        /// Whether `package` has a target's folder named for the module `name`, declaring
        /// something or not.
        func hasTarget(named name: String, in package: String) -> Bool {
            if let known = targets.withLock({ $0[package] }) { return known.contains(name) }
            let found = Set(Self.sourceRoots.flatMap { Self.contents(of: package + $0) }.map(Self.moduleName))
            targets.withLock { $0[package] = found }
            return found.contains(name)
        }

        private static func contents(of folder: String) -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        }

        /// Whether a Swift file of `folder` imports all of the module it is named for. Only a file
        /// that writes `import` and the name is parsed.
        private static func importsItself(_ folder: ModuleFolder) -> Bool {
            guard let files = FileManager.default.enumerator(atPath: folder.path) else { return false }
            while let file = files.nextObject() as? String {
                if file.hasSuffix(".docc") {
                    files.skipDescendants()
                    continue
                }
                guard file.hasSuffix(".swift"),
                      let source = try? String(contentsOfFile: folder.path + file, encoding: .utf8),
                      writesImport(of: folder.name, in: source) else { continue }
                let imported = ParsingStack.run {
                    ImportExtractor.importedModules(in: ParsingStack.parse(source, file: nil))
                }
                if imported.contains(folder.name) { return true }
            }
            return false
        }

        /// Whether `source` holds `import` and all of `name`: `import Logging` is not of `Log`.
        private static func writesImport(of name: String, in source: String) -> Bool {
            source.ranges(of: "import \(name)").contains { range in
                guard range.upperBound < source.endIndex else { return true }
                let next = source[range.upperBound]
                return !next.isLetter && !next.isNumber && next != "_"
            }
        }

        /// The module of a target whose folder is named `folder`. A path can spell a name
        /// decomposed that a file writes composed.
        private static func moduleName(of folder: String) -> String {
            ModuleQualifiers.c99Name(of: folder.precomposedStringWithCanonicalMapping)
        }

        /// The folders SwiftPM looks for targets in.
        private static let sourceRoots: Set<String> = ["Sources", "Source", "src", "srcs", "Tests", "Plugins"]
    }
}

/// Without the package read, no file has a module, so `ModA.Foo` means nothing to the lookup. These
/// read it by the target's folder. They are asked only where an edge would end, once the lookup has
/// found no type, and never by the lookup itself, nor for what an extension merges into: what any
/// other name means does not depend on them, so an edge the lookup ends stays where it is.
extension LayoutGraphBuilder.TypeLookup {
    /// The type that `written` means in `scope` by a target's folder, when it means nothing
    /// otherwise: `ModA.Foo`, or an alias the writer's own target declares as just that,
    /// `typealias Foo = ModA.Foo`. No other typealias is followed: with no module known, one of
    /// another target's, or the target of one that spells no module, could be found in a third. A
    /// typealias that `ModA.Foo` itself names is returned as it is, and has no box. `nil` in a file
    /// of a known module.
    func typeInFolder(named written: String, from scope: Scope) -> Declared? {
        guard scope.module == nil, scope.readsFolders else { return nil }
        return folderMatch(named: written, from: scope) ?? ownAlias(named: written, from: scope).flatMap { alias in
            alias.aliasTarget.flatMap { folderMatch(named: $0, from: alias.scope) }
        }
    }

    /// The typealias `written` means in `scope`, when the folder of the writer's own target has it.
    /// `nil` inside a type, where the name may mean a member of a type around it that this lookup
    /// cannot tell, as one `class Sub: ModA.Base` inherits, or when it may start at a module, as
    /// `Logger.Handler` may beside `extension Logger { typealias Handler = ModA.Foo }`.
    private func ownAlias(named written: String, from scope: Scope) -> Declared? {
        guard scope.enclosingTypes.isEmpty, let folder = moduleFolders.folder(of: scope.filePath),
              !written.contains(".") || !startsAtModule(written, from: scope),
              let alias = nearestMatch(qualifiedName(ofWritten: written, from: scope), from: scope, depth: 0)?.declared,
              moduleFolders.folder(of: alias.scope.filePath) == folder else { return nil }
        return alias
    }

    /// The declaration that `name`, a module's name and a type's in it, means by the module's
    /// folder, when no declaration goes by the whole name (`isDeclared(_:from:)`). As in Swift, the
    /// file must import that module or be in it, no type of the module's name may be in scope, and
    /// the file must see the type (`sees(_:in:from:)`). With no module known, any type of that name
    /// counts that is not private, and inside a type any nested one, which a type around the writer
    /// may have as a member. A package's own target comes before another's of its name, such as an
    /// example's, even where it does not declare the type itself. Only what that folder declares
    /// counts: whose `Foo` another target's `extension Foo` adds to is a guess.
    private func folderMatch(named name: String, from scope: Scope) -> Declared? {
        guard let dot = name.firstIndex(of: "."), scope.filePath != nil else { return nil }
        let qualifier = String(name[..<dot])
        let declared = declarations(named: String(name[name.index(after: dot)...])).filter { !$0.isExtension }
        guard !declared.isEmpty else { return nil }
        let writer = moduleFolders.folder(of: scope.filePath)
        guard startsAtModule(name, from: scope),
              !shadows(qualifier, from: scope, depth: 0), !isDeclared(name, from: scope),
              scope.enclosingTypes.isEmpty || !inheritableNames.nestedNames.contains(qualifier) else { return nil }
        let package = writer.flatMap {
            moduleFolders.hasTarget(named: qualifier, in: $0.package) ? $0.package : nil
        }
        let candidates = declared.filter { candidate in
            guard isVisible(candidate, from: scope, depth: 0),
                  let folder = moduleFolders.folder(of: candidate.scope.filePath),
                  folder.name == qualifier, package == nil || folder.package == package,
                  moduleFolders.folder(of: owningDeclaration(of: candidate, depth: 0)?.filePath) == folder,
                  moduleFolders.isModule(folder) else { return false }
            return isInModule(qualifier, scope) ? folder == writer : sees(candidate, in: folder, from: scope)
        }
        return scope.nearest(among: candidates, scope: \.rankScope)
    }

    /// Whether the first component of `name` can be a module in `scope`: one the file imports, or
    /// the one it is in.
    private func startsAtModule(_ name: String, from scope: Scope) -> Bool {
        let qualifier = String(name.prefix { $0 != "." })
        return canName(qualifier, modules: [], from: scope) || isInModule(qualifier, scope)
    }

    /// Whether the folder of the file in `scope` stands for the module `name`.
    private func isInModule(_ name: String, _ scope: Scope) -> Bool {
        moduleFolders.folder(of: scope.filePath).map { $0.name == name && moduleFolders.isModule($0) } ?? false
    }

    /// Whether a type or typealias goes by the whole of `name` in `scope`, one the diagram does not
    /// list included, as `Logger.Handler` after `extension Logger { typealias Handler = NSObject }`
    /// for a `Logger` outside the project. The lookup finds no type for it, but it is no module's.
    private func isDeclared(_ name: String, from scope: Scope) -> Bool {
        let qualified = qualifiedName(ofWritten: name, from: scope)
        return nearestMatch(qualified, from: scope, depth: 0) != nil
            || unlistedMembers[qualified.name]?.contains { isVisible($0, from: scope, depth: 0) } == true
    }

    /// Whether a file in `scope`, outside the module of the folder `owner`, sees `candidate`, one
    /// declared there and not private: `public`, `package` in the same package, or any in a module
    /// the file imports with `@testable`.
    private func sees(_ candidate: Declared, in owner: LayoutGraphBuilder.ModuleFolder, from scope: Scope) -> Bool {
        if scope.imports?.contains(ImportExtractor.testablePrefix + owner.name) == true { return true }
        let isSamePackage = moduleFolders.folder(of: scope.filePath)?.package == owner.package
        return access(of: candidate, depth: 0) >= (isSamePackage ? .package : .public)
    }
}
