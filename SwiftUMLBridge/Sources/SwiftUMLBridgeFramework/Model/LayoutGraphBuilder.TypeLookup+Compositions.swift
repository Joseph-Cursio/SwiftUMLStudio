// MARK: - Compositions

// The typealiases of a composition, as `typealias Person = Named & Aged`. One names no single type,
// so no chain of typealiases goes through it: a supertype written with it is one edge to each part
// (`TypeAliasResolver.splittingCompositions(in:unless:)`, #327). An extension of `TypeLookup` in
// another file does not see the builder's own names, so they are written out in full.
extension LayoutGraphBuilder.TypeLookup {
    /// The typealias of a composition that `name`, written in an inheritance clause in `scope`,
    /// means there, through any other typealias; `nil` when it means none.
    func composition(named name: String, from scope: LayoutGraphBuilder.Scope) -> LayoutGraphBuilder.Declared? {
        // Most sources declare none, and most supertypes are no typealias, so neither costs a lookup.
        guard !compositionLastComponents.isEmpty else { return nil }
        let last = LayoutGraphBuilder.InheritableNames.lastPart(of: name)
        guard compositionLastComponents.contains(last) || aliasLastComponents.contains(last),
              let declared = type(qualifiedName(ofWritten: name, from: scope), from: scope),
              declared.compositionParts != nil else { return nil }
        return declared
    }

    /// The type `name` means in `scope` when the nearest declaration of that name is a typealias of
    /// a composition, which can't be meant there: the nearest of the others. Without `--package`
    /// nothing says which targets a file sees, so the typealias may be one that it doesn't.
    func typeBesideCompositions(
        named name: String, from scope: LayoutGraphBuilder.Scope, depth: Int
    ) -> LayoutGraphBuilder.Declared? {
        let written = LayoutGraphBuilder.QualifiedName(name: name, root: .asWritten)
        let others = candidates(started(written, from: scope, depth: depth), from: scope, depth: depth)
            .filter { $0.compositionParts == nil }
        return scope.nearest(among: others, scope: \.rankScope).flatMap { aliased($0, depth: depth) }
    }

    /// The class that `written`, the first name of an inheritance clause in `scope`, means: itself,
    /// or the class among the parts of a composition, wherever it is written there, since Swift
    /// takes `typealias Base = P & Parent` as it takes `Parent & P`. `nil` when it means none that
    /// the project declares.
    func classNamed(
        _ written: String, from scope: LayoutGraphBuilder.Scope, depth: Int
    ) -> LayoutGraphBuilder.Declared? {
        var pending = [(name: written, scope: scope)]
        var followed: Set<ObjectIdentifier> = []
        while let next = pending.popLast() {
            let name = qualifiedName(ofWritten: next.name, from: next.scope, depth: depth)
            guard let type = type(name, from: next.scope, depth: depth) else { continue }
            if type.kind == .class { return type }
            guard let parts = type.compositionParts, followed.insert(type.declaration).inserted else { continue }
            pending += parts.reversed().map { ($0, type.scope) }
        }
        return nil
    }
}
