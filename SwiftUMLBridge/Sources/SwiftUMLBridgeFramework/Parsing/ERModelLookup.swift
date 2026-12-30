import SwiftSyntax

/// Tells which model the type of a property is, for the properties of one file (#341).
///
/// The names mean what they do in that file, so each has its own `DeclaredTypes`, with what it needs of the
/// other files. If several of those declare a type, as two targets can, the file's own counts, or else the one
/// nearest in the folders.
///
/// Only what the file can name is read of the others: for a property of type `State` not every `Feature.State`,
/// as many files can have one.
struct ERModelLookup {
    let types: DeclaredTypes
    private let file: ERModelFile
    /// The file that is read for each type of another file.
    private let homes: [DeclaredTypes.Path: Int]

    init(for index: Int, in known: ERTypeIndex) {
        let files = known.files
        file = files[index]
        var found: [DeclaredTypes.Path: Int] = [:]
        var chosen: [Int: Set<Int>] = [:]
        var names = known.withAliases(files[index].neededNames)
        var waiting = names
        while !waiting.isEmpty {
            let further = NeededNames(viewMode: .sourceAccurate)
            for other in known.files(declaring: names, nearestTo: index) {
                for (position, outline) in files[other].outlines.enumerated() {
                    let paths = outline.declared.keys
                    guard paths.contains(where: { $0.allSatisfy(names.contains) }),
                          files[index].declared.isDisjoint(with: paths),
                          paths.allSatisfy({ found[$0, default: other] == other }),
                          chosen[other, default: []].insert(position).inserted else { continue }
                    for path in paths { found[path] = other }
                    further.walk(ParsingStack.parse(outline.text, recordsNotices: false))
                }
            }
            waiting = known.withAliases(further.found).subtracting(names)
            names.formUnion(waiting)
        }
        homes = found
        let texts = chosen.sorted { $0.key < $1.key }.map { other, positions in
            StateMachineOutline.text(of: positions.sorted().map { files[other].outlines[$0] })
        }
        guard let tree = files[index].models.first?.root.as(SourceFileSyntax.self) else {
            preconditionFailure("a file without models has no properties to look up")
        }
        // What there is to say of these files was recorded when they were read.
        types = DeclaredTypes(in: tree, with: texts.map { ParsingStack.parse($0, recordsNotices: false) })
    }

    /// Where the models of all files are.
    struct Models {
        /// The paths of the models in each file that has any.
        let paths: [Int: [DeclaredTypes.Path]]
        let files: [ERModelFile]

        /// The models with this name, in the order of the files.
        func named(_ name: String) -> [(file: Int, path: DeclaredTypes.Path)] {
            paths.sorted { $0.key < $1.key }.flatMap { file, paths in
                paths.filter { $0.last == name }.map { (file, $0) }
            }
        }
    }

    /// The model that `names` are of where `node` is.
    func model(
        named names: [String], seenFrom node: some SyntaxProtocol, among models: Models, ownIndex: Int
    ) -> DeclaredTypes.Path? {
        guard let name = names.last else { return nil }
        let meaning = types.meaning(of: names, seenFrom: node)
        if let path = meaning.path {
            let home = file.declared.contains(path) ? ownIndex : homes[path]
            let known = home.map { models.paths[$0] ?? [] } ?? models.paths.values.flatMap(\.self)
            return known.contains(path) ? path : nil
        }
        let sameName = models.named(name)
        if names.count > 1, meaning == .nothing {
            // `Shop.Order` is `Order` with its module: that of this file, which it doesn't import, or one whose
            // folder is called `Shop`.
            let ofModule = sameName.filter { $0.path == Array(names.dropFirst()) }
            let inFolder = ofModule.first { models.files[$0.file].location.dropLast().contains(names[0]) }
            return (inFolder ?? (file.isImporting(names[0]) ? nil : ofModule.first))?.path
        }
        // What says that this is the model may be in a file that isn't read, or differ in the clauses of an
        // `#if`. All models with the name are one box.
        return sameName.first?.path
    }
}
