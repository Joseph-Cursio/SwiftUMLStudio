import Foundation

/// Collect file paths based on a set of constraints
public struct FileCollector: Sendable {
    /// default initializer
    public init() {
        // Public because a struct's implicit initializer is internal; there is no state to set.
    }

    /// get file urls for given constraints
    /// - Parameters:
    ///   - paths: array of file paths or just use `["."]`
    ///   - directory: root of recursive search
    ///   - fileOptions: containing include/exclude information via Globs
    /// - Returns: an array of URLs, each file once, in the order they were found
    public func getFiles(for paths: [String], in directory: String, honoring fileOptions: FileOptions?) -> [URL] {
        // Include globs choose the files themselves, so search the whole directory.
        let allFiles = getFiles(for: fileOptions?.include?.isEmpty == false ? ["."] : paths, in: directory)

        if let fileOptions, fileOptions.someProvided {
            BridgeLogger.shared.info("paths will be ignored in favor of configuration  \(fileOptions.description)")
        }
        return allFiles.filter(filter(in: directory, honoring: fileOptions))
    }

    /// Whether the globs of `fileOptions`, which start at `directory`, choose a file: not if any
    /// exclude glob matches it and, when there are include globs, only if one of them does.
    func filter(in directory: String, honoring fileOptions: FileOptions?) -> (URL) -> Bool {
        guard let fileOptions, fileOptions.someProvided else { return { _ in true } }
        let include = fileOptions.include ?? []
        let exclude = fileOptions.exclude ?? []
        let included = expandGlobs(include.joined(separator: ","), in: directory)
        let excluded = expandGlobs(exclude.joined(separator: ","), in: directory)

        // The globs are anchored where enumeration reports files, so test each
        // file in that form too: an explicit file argument keeps the spelling
        // it was given, which may run through a symlink.
        return { url in
            let path = enumeratedPath(of: url)
            if excluded.contains(where: { $0.matches(path) }) {
                return false
            }
            return include.isEmpty || included.contains { $0.matches(path) }
        }
    }

    /// The `paths`, as they are written, that name no file or directory. `getFiles` finds nothing
    /// there and says nothing, so a caller with paths from a user can.
    public func missingPaths(among paths: [String], in directory: String) -> [String] {
        paths.filter { !FileManager.default.fileExists(atPath: url(of: $0, in: directory).path) }
    }

    /// A file that several `paths` reach, as in `Sources Sources/App`, comes back once, where the
    /// first of them has it (#343). A link to a file is a file of its own, as it is to the globs:
    /// two targets can share a source that way, and each has its types.
    func getFiles(for paths: [String], in directory: String = FileManager.default.currentDirectoryPath) -> [URL] {
        guard paths.count > 1 else { return getFiles(for: url(of: paths.first ?? ".", in: directory)) }
        var seen = Set<String>()
        return paths.flatMap { getFiles(for: url(of: $0, in: directory)) }.filter { file in
            // `canonicalPath` has the name as stored, whatever its case in the path.
            seen.insert(isLink(file) ? enumeratedPath(of: file) : canonicalPath(file.path)).inserted
        }
    }

    private func isLink(_ file: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: file.path)) != nil
    }

    private func url(of path: String, in directory: String) -> URL {
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return URL(fileURLWithPath: directory).appendingPathComponent(path)
    }

    func getFiles(for url: URL) -> [URL] {
        // A search directory can itself be a symlink. Its resource values
        // describe the link, not the directory, and an enumerator started at
        // the link yields nothing, so walk the directory it resolves to. Files
        // come back under that real path, as they already do for a directory
        // with a symlinked parent.
        let directory = URL(fileURLWithPath: canonicalPath(url.path))
        let isDirectory = (try? directory.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        if isDirectory {
            var files = [URL]()
            let options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
            if let enumerator = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: options
            ) {
                for case let fileURL as URL in enumerator {
                    do {
                        let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .typeIdentifierKey]
                        let fileAttributes = try fileURL.resourceValues(forKeys: resourceKeys)
                        let isSwift = fileAttributes.typeIdentifier == "public.swift-source"
                        if fileAttributes.isRegularFile == true, isSwift {
                            files.append(fileURL)
                        }
                    } catch {
                        // Not `print`: the CLI writes the diagram to stdout, and this would land in it.
                        BridgeLogger.shared.warning("skipped \(fileURL.path): \(error.localizedDescription)")
                    }
                }
            }
            return files
        }
        // A path to nothing has no files (#343).
        return FileManager.default.fileExists(atPath: url.path) ? [url] : []
    }
}

private extension FileOptions {
    var someProvided: Bool {
        include?.isEmpty == false || exclude?.isEmpty == false
    }
}
