import Foundation

/// What an entry point is, and which code it is drawn from.
extension CallGraphExtractor {
    /// The one body an entry typed as `name.method`, where `name` can come to any of `types`
    /// (`TypeAliasResolver.entryTypes(of:)`), is drawn from, and `nil` when none is. Sequence and
    /// activity diagrams both start from it, so they draw the same code (#235). A body counts
    /// however little it does: a `run` with no calls is still that type's. Only a member that can
    /// be named from outside a body counts, so not a function local to a body, nor a member of a
    /// type local to one. Each of `types` in turn: a top-level type's body or an extension filed
    /// under that spelling, so `extension OB.IB` is `OB.IB` whichever file is read first, then a
    /// nested type whose whole spelling it is, so `OB.IB.run` is the `run` of an `IB` declared
    /// inside `OB`. Failing every type, a nested type of the innermost name `name` was typed as,
    /// which is how the entry list offers it: `IB` from a typealias is the top-level `IB`, not
    /// `OC.IB` (#234). Where several bodies are met, as overloads, or as same-named nested types,
    /// the first is drawn, in the order the files were read and the code is written in each.
    static func entryBody(
        named name: String, among types: [String], method: String, in bodies: [CallBody]
    ) -> CallBody? {
        let named = bodies.filter { $0.isNameable && $0.method == method }
        for type in types {
            if let body = named.first(where: { $0.depth == 1 && $0.path == type }) { return body }
            if let body = named.first(where: { $0.depth > 1 && $0.path == type }) { return body }
        }
        return named.first { $0.depth > 1 && ($0.type == name || $0.path == name) }
    }

    /// Collect every `Type.method` entry point defined across the given source paths.
    static func entryPoints(for paths: [String]) -> [String] {
        let sources = readSources(for: paths)
        let aliases = TypeAliasResolver(sources: sources)
        var allMethods = Set<String>()
        for source in sources {
            allMethods.formUnion(extract(from: source.contents, file: source.file, aliases: aliases).methods)
        }
        return allMethods.sorted()
    }

    /// Every readable Swift file under `paths`, in `FileCollector` order, with its contents.
    static func readSources(for paths: [String]) -> [(file: URL, contents: String)] {
        FileCollector().getFiles(for: paths).compactMap { file in
            (try? String(contentsOf: file, encoding: .utf8)).map { (file, $0) }
        }
    }

    /// An entry point as it was typed in, such as the halves of the CLI's `--entry`, named as
    /// `entryPoints(for:)` lists it: each name, and each component of a dotted type, as Swift
    /// reads it. So `` `Plain`.helper `` is `Plain.helper`, which it calls (#123), and
    /// `Keyed.default` is `` Keyed.`default` ``, as a call written `self.default()` names it (#130).
    static func listedEntryPoint(type: String, method: String) -> (type: String, method: String) {
        (type.canonicalDottedName, method.canonicalMemberIdentifier)
    }
}
