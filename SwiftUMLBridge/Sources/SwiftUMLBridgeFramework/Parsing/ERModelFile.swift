import Foundation
import SwiftSyntax

private final class ModelFinder: SyntaxVisitor {
    private(set) var models: [ClassDeclSyntax] = []

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        if ERModelExtractor.hasModelAttribute(node.attributes) { models.append(node) }
        // A class can have models inside it, whether it is one or not (#340).
        return .visitChildren
    }
}

/// A file, for `ERModelExtractor`: its `@Model` classes and what it declares.
struct ERModelFile {
    /// The names of the folders that it is in, from the root on, then its own.
    let location: [String]
    /// Empty if it has no `@Model` class. A class keeps the whole file in memory.
    let models: [ClassDeclSyntax]
    /// What other files see of its types.
    let outlines: [StateMachineOutline]
    /// The paths of all its types and typealiases. Empty if it has no `@Model` class.
    let declared: Set<DeclaredTypes.Path>

    /// Call it inside `ParsingStack.run`.
    init(_ source: String, at url: URL?) {
        let tree = ParsingStack.parse(source, file: url)
        location = url?.standardizedFileURL.pathComponents ?? []
        let finder = ModelFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        models = finder.models
        outlines = StateMachineOutliner.outlines(of: tree)
        declared = models.isEmpty ? [] : Set(
            StateMachineOutliner.outlines(of: tree, includesHidden: true).flatMap(\.declared.keys)
        )
    }

    /// Whether the file imports the module `name`.
    func isImporting(_ name: String) -> Bool {
        guard let tree = models.first?.root.as(SourceFileSyntax.self) else { return false }
        return ImportExtractor.importedModules(in: tree).contains(name)
    }

    /// How many folders this file and `other` are both in.
    func nearness(to other: Self) -> Int {
        zip(location, other.location).prefix { $0 == $1 }.count
    }

    /// The names that the lookup of a property's type can need: those in the types and initial values of the
    /// properties, in the typealiases of the file, and of the types that it declares, extends or inherits from.
    var neededNames: Set<String> {
        let names = NeededNames(viewMode: .sourceAccurate)
        for model in models {
            for case let property? in model.memberBlock.members.declarationsInEveryClause.map({
                $0.as(VariableDeclSyntax.self)
            }) {
                property.bindings.forEach(names.add)
            }
        }
        if let tree = models.first?.root { names.walk(tree) }
        return names.found.union(declared.joined())
    }
}
