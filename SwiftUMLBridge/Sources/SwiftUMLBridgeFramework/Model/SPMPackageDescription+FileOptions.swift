import Foundation

public extension SPMPackageDescription {
    /// This package with only the source files that `fileOptions` choose: of those in its targets,
    /// the ones an include matches, or all without includes, less those an exclude matches (#343).
    /// A diagram of it still reads what the other files import.
    /// - Parameters:
    ///   - fileOptions: containing include/exclude information via Globs
    ///   - packageRoot: the directory the targets' paths start at
    ///   - directory: the directory the globs start at
    func choosingSources(honoring fileOptions: FileOptions?, packageRoot: URL, in directory: String) -> Self {
        let isChosen = FileCollector().filter(in: directory, honoring: fileOptions)
        return Self(name: name, targets: targets.map { target in
            let root = packageRoot.appendingPathComponent(target.path)
            let chosen = target.sources.filter { isChosen(root.appendingPathComponent($0)) }
            var copy = SPMTargetDescription(
                name: target.name,
                kind: target.kind,
                path: target.path,
                sources: chosen,
                dependencies: target.dependencies,
                enablesMemberImportVisibility: target.enablesMemberImportVisibility
            )
            copy.leftOutSources = target.leftOutSources + target.sources.filter { !chosen.contains($0) }
            return copy
        })
    }
}
