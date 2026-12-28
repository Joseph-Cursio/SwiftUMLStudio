import Foundation

/// Determines whether to generate a type-level or module-level dependency graph.
public enum DepsMode: String, CaseIterable, Sendable {
    /// Type-to-type edges from inheritance and protocol conformance.
    case types = "Types"
    /// Module-to-module edges from `import` statements.
    case modules = "Modules"
}

/// Generates dependency graph scripts from Swift source files.
public struct DependencyGraphGenerator: DependencyGraphGenerating, Sendable {
    public init() {
        // Public because a struct's implicit initializer is internal; there is no state to set.
    }

    /// Generate a `DepsScript` from Swift files at the given paths.
    ///
    /// - Parameters:
    ///   - paths: Paths to Swift source files or directories.
    ///   - mode: Whether to build a type-level or module-level graph.
    ///   - configuration: Diagram configuration (format, filters, etc.)
    /// - Returns: A rendered `DepsScript`.
    public func generateScript(
        for paths: [String],
        mode: DepsMode,
        with configuration: Configuration = .default
    ) -> DepsScript {
        let files = FileCollector().getFiles(for: paths)
        let edges: [DependencyEdge]

        switch mode {
        case .types:
            edges = extractTypeEdges(from: files, configuration: configuration)

        case .modules:
            edges = extractModuleEdges(from: files, configuration: configuration)
        }

        let model = DependencyGraphModel(edges: edges)
        return DepsScript(model: model, configuration: configuration)
    }

    /// Extract raw dependency edges without rendering to diagram text.
    public func extractEdges(
        for paths: [String],
        mode: DepsMode,
        with configuration: Configuration = .default
    ) -> [DependencyEdge] {
        let files = FileCollector().getFiles(for: paths)
        switch mode {
        case .types:
            return extractTypeEdges(from: files, configuration: configuration)

        case .modules:
            return extractModuleEdges(from: files, configuration: configuration)
        }
    }

    /// Generate a module-aware dependency graph from a parsed SPM package
    /// description. In `.modules` mode each target's `target_dependencies`
    /// become edges directly (authoritative — no source-level import parse),
    /// and each node is tagged with its target kind (`<<library>>` /
    /// `<<executable>>`) so emitters can stereotype them. In `.types` mode
    /// each end of an inheritance/conformance edge is tagged with its type's
    /// module: the target that declares the type the writer's file means,
    /// through its imports, as the class diagram reads it (#202), or, for a
    /// type outside the package, the first target in path order that extends
    /// it (`PackageTypeOwners`). So an extension's edge carries its type's
    /// module, not necessarily its own. Test targets are excluded.
    public func generateScript(
        forPackage description: SPMPackageDescription,
        packageRoot: URL,
        mode: DepsMode,
        with configuration: Configuration = .default,
        sdkPath: String? = nil
    ) -> DepsScript {
        let edges: [DependencyEdge]
        let kinds: [String: SPMTargetDescription.Kind]

        switch mode {
        case .modules:
            edges = extractModuleEdges(forPackage: description, configuration: configuration)
            kinds = Dictionary(
                uniqueKeysWithValues: description.targets
                    .filter { $0.kind != .test && !shouldExclude(name: $0.name, configuration: configuration) }
                    .map { ($0.name, $0.kind) }
            )

        case .types:
            edges = extractTypeEdges(
                forPackage: description,
                packageRoot: packageRoot,
                configuration: configuration,
                sdkPath: sdkPath
            )
            kinds = [:]
        }

        let model = DependencyGraphModel(edges: edges, targetKinds: kinds)
        return DepsScript(model: model, configuration: configuration)
    }

    // MARK: - Types mode

    private func extractTypeEdges(from files: [URL], configuration: Configuration) -> [DependencyEdge] {
        // Every file is parsed before any edge is drawn, so a typealias in one file is followed
        // from all the others (#125).
        let items = files.flatMap { SyntaxStructure.create(from: $0)?.substructure ?? [] }
        return typeEdges(from: items, configuration: configuration).map(\.edge)
    }

    /// The inheritance and conformance edges of `items`, each from a declaration to a supertype
    /// it names. For a package (`owners`), each end is tagged with its type's module (#209): the
    /// module of the declaration the class diagram ends that edge on, read through the writer's
    /// imports (`TypeAliasResolver.declaringModule(of:from:)`, #202), so where ModA and ModB each
    /// declare a `Base` and the file imports only ModB, its `Base` is ModB's. A declaration's own
    /// end is its own module, and an extension's that of the type it extends. A name for which
    /// the writer's file sees no project type means one outside the package, as Swift's `String`
    /// or `Identifiable` beside a target's own: it takes the first module that extends it
    /// (`PackageTypeOwners.extendingModule(of:)`), and none where no module does, and no module
    /// declares it; an extension of a package type tags no type outside it. A package's ends
    /// also read a module qualifier, so `ModB.Base` ends on ModB's `Base`
    /// (`TypeAliasResolver.resolveReadingModules(_:from:)`), and an extension's end is the type
    /// it extends, as the class diagram finds it, so `extension ModB.Base` is ModB's `Base`, and
    /// `extension Alias`, for an alias of a package type, that type. Loose files carry no tags.
    /// A supertype written through a typealias of a composition is an edge to each part (#327), and
    /// a declaration has one edge to a type, though two of its compositions share it.
    ///
    /// A nested type has edges of its own, from its name with the types around it, `Outer.Inner`,
    /// as class diagrams name it. A supertype's generic arguments are left out, so `Box<Int>` ends
    /// on `Box` (#303).
    private func typeEdges(
        from items: [SyntaxStructure],
        configuration: Configuration,
        inPackage: Bool = false
    ) -> [PackageTypeEdge] {
        let declarations = items.populateNestedTypes()
        let aliases = TypeAliasResolver(flattened: declarations)
        let owners = inPackage ? PackageTypeOwners.recordingExtensions(of: items, aliases: aliases) : nil
        var edges: [PackageTypeEdge] = []
        for item in declarations {
            guard let basis = typeEdgeBasis(for: item, configuration: configuration) else { continue }
            let isExtension = item.kind == .extension
            let fromDeclaring = owners == nil ? nil : isExtension ? aliases.extendedTypeModule(of: item) : item.module
            let fromName = owners != nil && isExtension ? aliases.extendedTypeName(of: item) ?? basis.name : basis.name
            guard !shouldExcludeType(named: fromName, configuration: configuration) else { continue }
            let fromModule = owners.flatMap { fromDeclaring ?? $0.extendingModule(of: basis.name) }
            let endName = { (parent: SyntaxStructure.CarriedSupertype) in
                supertypeName(
                    of: parent, aliases: aliases, configuration: configuration, readingModules: owners != nil
                )
            }
            let scope = DeclarationScope(of: item)
            let parents = aliases.splittingCompositions(
                in: basis.inheritedTypes.map { SyntaxStructure.CarriedSupertype(supertype: $0, scope: scope) }
            ) { endName($0) == nil }
            var ends: Set<[String?]> = []
            for parent in parents {
                guard let parentName = endName(parent) else { continue }
                let toDeclaring = owners == nil ? nil : parent.supertype.name.flatMap {
                    aliases.declaringModule(of: $0.removeAngleBracketsWithContent(), from: parent.scope)
                }
                guard ends.insert([parentName, toDeclaring]).inserted else { continue }
                edges.append(PackageTypeEdge(
                    edge: DependencyEdge(
                        from: fromName,
                        toNode: parentName,
                        kind: basis.edgeKind,
                        fromModule: fromModule,
                        toModule: owners.flatMap { toDeclaring ?? $0.extendingModule(of: parentName) }
                    ),
                    fromDeclaring: fromDeclaring,
                    toDeclaring: toDeclaring
                ))
            }
        }
        return edges
    }

    /// The name an edge to the supertype `parent` ends on: the type it comes to where it is
    /// written, so `struct S: Q` after `typealias Q = Proto` ends on `Proto` (#125), by the name
    /// that type's own edges start at.
    /// `nil` when the name as written, with or without its generic arguments, or the type it comes
    /// to is excluded. `readingModules` reads a module qualifier, for a package's ends.
    private func supertypeName(
        of parent: SyntaxStructure.CarriedSupertype,
        aliases: TypeAliasResolver,
        configuration: Configuration,
        readingModules: Bool
    ) -> String? {
        guard let written = parent.supertype.name, !shouldExclude(name: written, configuration: configuration) else {
            return nil
        }
        let name = written.removeAngleBracketsWithContent()
        guard !shouldExclude(name: name, configuration: configuration) else { return nil }
        let resolved = readingModules
            ? aliases.resolveReadingModules(name, from: parent.scope) : aliases.resolve(name, from: parent.scope)
        let end = aliases.recordedName(of: name, from: parent.scope) ?? resolved
        let isExcluded = [resolved, end].contains { shouldExcludeType(named: $0, configuration: configuration) }
        return isExcluded ? nil : end
    }

    // MARK: - Modules mode

    /// An import edge is dropped when either module matches `elements.exclude` (#161).
    private func extractModuleEdges(from files: [URL], configuration: Configuration) -> [DependencyEdge] {
        var edges: [DependencyEdge] = []

        for file in files {
            let sourceModule = file.deletingLastPathComponent().lastPathComponent
            guard !shouldExclude(name: sourceModule, configuration: configuration),
                  let source = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let importEdges = ImportExtractor.extract(from: source, sourceModule: sourceModule, file: file)
            for importEdge in importEdges
            where !shouldExclude(name: importEdge.importedModule, configuration: configuration) {
                edges.append(DependencyEdge(
                    from: importEdge.sourceModule,
                    toNode: importEdge.importedModule,
                    kind: .imports
                ))
            }
        }

        return edges
    }

    // MARK: - Package mode

    /// An excluded target, and every edge to or from it, is left out (#161).
    private func extractModuleEdges(
        forPackage description: SPMPackageDescription,
        configuration: Configuration
    ) -> [DependencyEdge] {
        var edges: [DependencyEdge] = []
        let internalTargets = Set(
            description.targets
                .filter { $0.kind != .test }
                .map(\.name)
        )

        for target in description.targets
        where target.kind != .test && !shouldExclude(name: target.name, configuration: configuration) {
            for dependency in target.dependencies
            where !shouldExclude(name: dependency, configuration: configuration) {
                let toModule = internalTargets.contains(dependency) ? dependency : nil
                edges.append(DependencyEdge(
                    from: target.name,
                    toNode: dependency,
                    kind: .imports,
                    fromModule: target.name,
                    toModule: toModule
                ))
            }
        }

        return edges
    }

    private func extractTypeEdges(
        forPackage description: SPMPackageDescription,
        packageRoot: URL,
        configuration: Configuration,
        sdkPath: String?
    ) -> [DependencyEdge] {
        // The declarations' imports are widened with `@_exported` re-exports, as the class
        // diagram reads them.
        let parsedItems = SyntaxStructure.declarations(
            inPackage: description, packageRoot: packageRoot, sdkPath: sdkPath
        )
        // A split name is excluded by its drawn spelling too, and by its module's, so
        // `--exclude ModA.Base` hides ModA's `Base` where ModB's is drawn beside it.
        return PackageTypeEdge.drawn(typeEdges(from: parsedItems, configuration: configuration, inPackage: true)) {
            shouldExclude(name: $0, configuration: configuration)
        }
    }

    /// Common per-item gate for type-edge extraction: apply the skip filter, then
    /// return the element name, its non-empty inherited types, and the edge kind.
    /// Classes inherit from their first parent; structs, enums, actors, and
    /// protocols always conform. Returns `nil` when the item yields no edges.
    private func typeEdgeBasis(
        for item: SyntaxStructure,
        configuration: Configuration
    ) -> TypeEdgeBasis? {
        guard !shouldSkip(element: item, configuration: configuration),
              let name = item.fullName,
              let inheritedTypes = item.inheritedTypes,
              !inheritedTypes.isEmpty else { return nil }
        let edgeKind: DependencyEdgeKind = (item.kind == .class) ? .inherits : .conforms
        return TypeEdgeBasis(name: name, inheritedTypes: inheritedTypes, edgeKind: edgeKind)
    }

    /// The inputs a single declaration contributes to type-edge extraction:
    /// its name, its non-empty inherited types, and whether those are
    /// inheritance or conformance edges.
    private struct TypeEdgeBasis {
        let name: String
        let inheritedTypes: [SyntaxStructure]
        let edgeKind: DependencyEdgeKind
    }

    // MARK: - Filtering helpers

    func shouldSkip(element: SyntaxStructure, configuration: Configuration) -> Bool {
        guard let kind = element.kind else { return true }
        guard ElementKind.processable.contains(kind) else { return true }

        // Access-level filtering (--public-only maps to configuration.elements.havingAccessLevel)
        if kind != .extension {
            let allowed: [ElementAccessibility] = configuration.elements
                .havingAccessLevel.compactMap { ElementAccessibility(orig: $0) }
            let effective = element.accessibility ?? ElementAccessibility.internal
            guard allowed.contains(effective) else { return true }
        }

        // Name exclusion, of a nested type by its own name or its full one, as in class diagrams.
        return element.isExcluded(byPatterns: configuration.elements.exclude)
    }

    /// Whether the type `name`, with the types around it, matches `elements.exclude` by that name or
    /// by its own: `Inner` for `Outer.Inner`.
    private func shouldExcludeType(named name: String, configuration: Configuration) -> Bool {
        shouldExclude(name: name, configuration: configuration)
            || shouldExclude(name: LayoutGraphBuilder.InheritableNames.lastPart(of: name), configuration: configuration)
    }

    /// Whether `name`, a type or module, matches `elements.exclude` (`deps --exclude`).
    func shouldExclude(name: String, configuration: Configuration) -> Bool {
        guard let excludePatterns = configuration.elements.exclude else { return false }
        // Names are read as Swift reads them (#123), so a pattern is too: `` `Base` `` is `Base`.
        return excludePatterns.contains { name.isMatching(searchPattern: $0.canonicalDottedName) }
    }
}
