// MARK: - Test folders

extension LayoutGraphBuilder {
    /// The folders of a file's path that say whether it is source code or a test's
    /// (`TestFolders`), each by a number, so comparing two files' folders reads no path.
    struct FileFolders {
        /// The folders named `Tests`, and the package's folder each is in.
        var tests: [(package: Int, folder: Int)] = []
        /// The folders named `Sources`.
        var sources: [Int] = []
        /// The innermost of `sources`, unless a `Tests` is in that.
        var ownSource: Int?
        /// The folders in the outermost `Tests`, as spelled and as Swift names a target so spelled:
        /// the file's target among them, where that has its folder's name. None with the name of an
        /// SDK module, as `Tests/AppTests/SwiftUI`: a file that imports that means the SDK's.
        var targets: Set<String> = []
    }

    /// The `Tests` folders of the packages read without their descriptions, which source code does
    /// not see into.
    ///
    /// Without a description no file has a module, so a type of an outside module could end an edge
    /// on a test's type of its name: `extension ASN1ObjectIdentifier` in `Sources/CryptoExtras`, of
    /// a type of swift-asn1, on one that `Tests/CryptoTests` declares (#302). No source target
    /// imports a test target, so code in `Sources` does not mean what is in `Tests`.
    ///
    /// Only what surely is so is left out, as a hidden type may be the only one an edge can end on:
    /// - The folder is `Tests` with a `Sources` beside it that a file was read from, SwiftPM's
    ///   layout. `Sources/App/Features/Tests`, an app's own folder, has none.
    /// - The writer is in a `Sources`, not in benchmarks, examples or other tests, which may share
    ///   the type's target or import it by a name its folder does not have.
    /// - Its file imports neither a folder's target nor a test framework: a target in `Sources` can
    ///   be a test runner that compiles the tests too, as RxSwift's `AllTestz`.
    struct TestFolders {
        private var foldersOfFile: [String: FileFolders] = [:]
        /// A number for each folder's path, in bytes, as the paths are compared elsewhere.
        private var numbers: [[UInt8]: Int] = [:]
        /// The folders with a `Sources` that a file was read from.
        private var packages: Set<Int> = []
        private var hasTests = false

        /// Notes the folders of the files of `items` that are of no known module, and of the
        /// extensions merged into them: what one of those conforms to is read in its own file,
        /// which may hold nothing else.
        mutating func record(_ items: [SyntaxStructure]) {
            for item in items {
                if item.module == nil, let file = item.sourceLocation?.filePath { record(file) }
                record(item.mergedExtensions)
            }
        }

        private mutating func record(_ file: String) {
            guard foldersOfFile[file] == nil else { return }
            let path = Array(file.utf8)
            var folders = FileFolders()
            var start = 0
            while let end = path[start...].firstIndex(of: UInt8(ascii: "/")) {
                let name = String(bytes: path[start..<end], encoding: .utf8) ?? ""
                if !folders.tests.isEmpty, !Scope.sdkModules.contains(name) {
                    folders.targets.formUnion([name, ModuleQualifiers.c99Name(of: name)])
                }
                if Self.sourceNames.contains(name) {
                    let folder = number(path[...end])
                    packages.insert(number(path[..<start]))
                    folders.sources.append(folder)
                    folders.ownSource = folder
                } else if name == "Tests" {
                    folders.tests.append((number(path[..<start]), number(path[...end])))
                    folders.ownSource = nil
                    hasTests = true
                }
                start = end + 1
            }
            foldersOfFile[file] = folders
        }

        private mutating func number(_ path: ArraySlice<UInt8>) -> Int {
            let key = Array(path)
            if let known = numbers[key] { return known }
            numbers[key] = numbers.count
            return numbers.count - 1
        }

        /// Whether code in `writer` does not see the types of `file`, as it is in a test folder.
        /// Never when the writer's imports are not known. Of the writer it goes by its imports and
        /// `writersFolder(_:)` alone, so a memo can hold what it depends on.
        func hide(_ file: String, from writer: Scope) -> Bool {
            guard hasTests, let folders = foldersOfFile[file], !folders.tests.isEmpty,
                  let path = writer.filePath, let imports = writer.imports,
                  let writers = foldersOfFile[path], let source = writers.ownSource, !folders.sources.contains(source),
                  folders.tests.contains(where: { test in
                      packages.contains(test.package) && !writers.tests.contains { $0.folder == test.folder }
                  })
            else { return false }
            return !imports.contains { written in
                // `Support.Base` for `import class Support.Base`.
                let module = written.utf8.firstIndex(of: UInt8(ascii: ".")).map { String(written[..<$0]) } ?? written
                return module == "XCTest" || module == "Testing" || folders.targets.contains(module)
            }
        }

        /// The number of the `Sources` that `writer`'s file is in, or `nil` when it is in none, or
        /// when no file read is in a test folder, so nothing is hidden.
        func writersFolder(_ writer: Scope) -> Int? {
            guard hasTests, let file = writer.filePath else { return nil }
            return foldersOfFile[file]?.ownSource
        }

        /// The folders SwiftPM looks for a package's other targets in.
        private static let sourceNames: Set<String> = ["Sources", "Source", "src", "srcs"]
    }
}
