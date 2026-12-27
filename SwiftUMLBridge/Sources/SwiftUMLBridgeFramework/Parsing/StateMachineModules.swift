import Foundation

/// The modules that a project's files are in, going by their folders and by what the files import, and so what
/// one file sees of another.
struct StateMachineModules {
    /// The module of each file, if its folder is named for one that some file imports.
    private let modules: [String?]
    /// What each file imports, with what comes along with that.
    private let imports: [Set<String>]
    private let folders: [String?]

    /// More frameworks whose names folders have. A project's own module can be called so too, but what imports
    /// it then sees more than it should, and not less.
    private static let frameworks: Set<String> = DeclarationScope.sdkModules.union([
        "AVKit", "Charts", "CloudKit", "HealthKit", "Photos", "Speech", "TipKit", "Vision", "WebKit",
    ])

    init(files: [StateMachineProject.File]) {
        let targets = files.map { Self.folderOfTarget($0.url.path) }
        let ownImports = files.map { $0.scope.imports ?? [] }
        let imported = ownImports.reduce(into: Set<String>()) { $0.formUnion($1) }
        // A folder can have the name of a framework. Its files import that, and none imports its own module.
        let selfImported = Set(zip(targets, ownImports).compactMap { folder, own in
            folder.flatMap { own.isDisjoint(with: Self.names(of: $0)) ? nil : $0 }
        })
        modules = targets.map { folder -> String? in
            guard let folder, !selfImported.contains(folder) else { return nil }
            return Self.names(of: folder).first {
                imported.contains($0) && !Self.frameworks.contains($0)
            }
        }
        var reexports: [String: Set<String>] = [:]
        for (folder, file) in zip(targets, files) where !file.reexports.isEmpty {
            for name in folder.map(Self.names(of:)) ?? [] { reexports[name, default: []].formUnion(file.reexports) }
        }
        folders = targets
        imports = zip(targets, ownImports).map { folder, own in
            guard !reexports.isEmpty else { return own }
            var all = own
            // Swift lets every file of a module see what one of them re-exports.
            var waiting = Array(own) + (folder.map(Self.names(of:)) ?? []).flatMap { reexports[$0] ?? [] }
            var seen: Set<String> = []
            while let next = waiting.popLast() {
                guard seen.insert(next).inserted else { continue }
                all.insert(next)
                waiting += reexports[next] ?? []
            }
            return all
        }
    }

    /// Whether code in the file `reader` sees what `file` declares, as far as the modules are known. `name` is
    /// of the outermost type, and `access` its access level if `file` declares it. Members of an extension have
    /// levels of their own.
    func isVisible(_ file: Int, from reader: Int, declaring name: String, access: ElementAccessibility?) -> Bool {
        guard let module = modules[file], module != modules[reader], folders[file] != folders[reader] else {
            return true
        }
        let known = imports[reader]
        if known.contains(ImportExtractor.testablePrefix + module) { return true }
        // `import enum Core.Phase` shows only that.
        guard known.contains(module) || known.contains("\(module).\(name)") else { return false }
        return access.map { $0 >= .package } ?? true
    }

    /// Whether two files are in one module, as far as that is known.
    func areTogether(_ file: Int, _ other: Int) -> Bool { modules[file] == modules[other] }

    /// What Swift code can call the module of the target in `folder`.
    private static func names(of folder: String) -> [String] { [folder, ModuleQualifiers.c99Name(of: folder)] }

    /// The folder of the target that the file at `path` is in, by SwiftPM's layout: `Core` in
    /// `Sources/Core/Phase.swift`.
    private static func folderOfTarget(_ path: String) -> String? {
        var path = path
        return path.withUTF8 { bytes in
            DeclarationScope.moduleDirectory(of: bytes, from: 0, afterRoot: false)
                .flatMap { String(bytes: $0, encoding: .utf8) }
        }
    }
}
