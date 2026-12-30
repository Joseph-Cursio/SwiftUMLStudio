import Foundation

// MARK: - Edge Ends

/// What `buildClassDiagram` resolves its edges through, kept apart so the builder itself
/// stays a readable size.
extension LayoutGraphBuilder {
    /// Where a declaration lives, for picking among types that share a name.
    typealias Scope = DeclarationScope

    /// One end of a `PendingEdge`, known by node id or — until every node exists — by what owns it.
    enum EdgeEnd {
        case node(String)
        /// A type written as `name` in the inheritance clause of a declaration in `scope`, which
        /// may name a member of a type around it (`TypeLookup.qualifiedName(ofWritten:from:)`).
        case named(String, from: Scope)
        /// A particular declaration, or its name as seen from its own scope when it is not drawn.
        case declaration(ObjectIdentifier, name: String, scope: Scope)
        /// The type an extension extends, as seen from the extension's scope
        /// (`TypeLookup.extendedType(named:from:isSugared:depth:)`); the extension itself when the
        /// diagram draws no such type.
        case extended(ObjectIdentifier, name: String, scope: Scope, isSugared: Bool)
        /// Where the extension's own edge ends: as `extended`, or on a type that only its target's
        /// folder tells (`TypeLookup.typeInFolder(named:from:)`). The types nested in such an
        /// extension hang off its box, which `mergeExtensions` keeps.
        case extensionEdge(ObjectIdentifier, name: String, scope: Scope, isSugared: Bool)
    }

    /// The type an extension extends, as the extension writes it: what
    /// `TypeLookup.extendedType(named:from:isSugared:depth:)` looks up.
    struct ExtensionTarget {
        let name: String
        let scope: Scope
        /// The extension's `SyntaxStructure.isSugared`.
        let isSugared: Bool
    }

    /// A declaration as `TypeLookup` recorded it: the name it is recorded under, and its place
    /// in recording order.
    struct RecordedDeclaration {
        let name: String
        let order: Int
        let declared: Declared
    }

    /// Which declaration a type's name means where it is written. `EdgeEndIds` resolves edge
    /// ends by it, and `mergeExtensions` picks the type an extension merges into by it, so the box
    /// that shows an extension's members is the box its nested types hang off (#107).
    struct TypeLookup {
        private var declaredForName: [String: [Declared]] = [:]
        /// `declaredForName` without its extensions, which a name never means. A name is looked
        /// up among these, so a namespace's thousand extensions do not slow a lookup of its name.
        private(set) var typesForName: [String: [Declared]] = [:]
        /// `typesForName` by the file each ranks in (`Declared.rankScope`), so a name with a
        /// candidate in the writer's own file, which `DeclarationScope.nearest` always picks, is
        /// looked up there alone.
        private(set) var typesForNameInFile: [String: [String: [Declared]]] = [:]
        /// The files that declare a type or typealias recorded under each name, or that it ranks
        /// in. Those can differ for a typealias an extension adds, which `memberRank` can rank in the
        /// extended type's file, given a module. A `private` one is seen only by the file declaring
        /// it, and whatever ranks in a file comes first only there, so a writer in such a file
        /// doesn't share (`TypeLookup.ownFileBears(on:_:)`).
        private(set) var filesOfName: [String: Set<String>] = [:]
        /// Each declaration as recorded, by its identity.
        private(set) var recordForDeclaration: [ObjectIdentifier: RecordedDeclaration] = [:]
        /// The type each declaration's enclosing extension extends, once worked out
        /// (`enclosingExtensionType(of:depth:)`); `record` starts a new one.
        private(set) var enclosingTypes = EnclosingTypes()
        /// The type each first component means (`started(_:from:depth:)`), and what names built on
        /// the types around a writer take (`EnclosingLookups`), once worked out; `record` and a
        /// change of `unlistedMembers` start new ones.
        private(set) var nameStarts = NameStarts()
        private(set) var enclosingLookups = EnclosingLookups()
        /// The type each typealias comes to (`aliased(_:depth:readingModules:chain:)`).
        private(set) var aliasTargets = AliasWalks<Declared?>()
        /// The name each typealias comes to (`resolvedName(of:from:readingModules:depth:)`).
        private(set) var aliasNameTargets = AliasWalks<String>()
        /// The sure name each typealias comes to, `nil` for none (`sureResolvedName(of:from:depth:)`).
        private(set) var aliasSureNames = AliasWalks<String?>()
        /// The names a type declared in an extension is recorded under, which tell a dotted name as
        /// written apart (`fitsEachAlone(_:from:)`), as an unlisted member so declared does too
        /// (`unlistedNamesWithExtendedTypes`).
        private(set) var namesWithExtendedTypes: Set<String> = []
        /// What follows a recorded dotted name's first component, `Foo.V` for `ModA.Foo.V` (`mayBeStartedMember`).
        private(set) var namesPastFirstComponent: Set<String> = []
        /// Every extension recorded, with the name it was recorded under, in recording order.
        private(set) var recordedExtensions: [(name: String, declared: Declared)] = []
        /// The names a typealias is recorded under (`namesTypealias(_:)`), so asking costs no scan
        /// of a name's many same-named types.
        private(set) var aliasNames: Set<String> = []
        /// The last component of each name in `aliasNames`, the name a typealias is written by.
        private(set) var aliasLastComponents: Set<String> = []
        /// The last component of the name of each typealias of a composition (`composition(named:from:)`).
        private(set) var compositionLastComponents: Set<String> = []
        /// The names that may be a member a superclass declares, so another costs no lookup of one
        /// (`inheritedMember(_:from:depth:readingModules:)`).
        var inheritableNames = InheritableNames()
        /// The superclass of each class, once worked out (`superclass(of:depth:)`); `record`
        /// starts a new one.
        private(set) var superclasses = EnclosingTypes()
        /// A qualifier must name one of these modules to be read as a module (#124).
        private(set) var modules = ModuleQualifiers()
        /// The test folders of files of no known module, whose types source code never means (#302).
        var testFolders = TestFolders()
        /// The modules that files of no known module seem to be in, for a name the lookup finds no
        /// type for (`typeInFolder(named:from:)`).
        let moduleFolders = ModuleFolders()
        /// The nested types the items do not list, as while nested types are hidden, and their
        /// typealiases, by full name (`unlistedMembers(of:named:)`). Never what a name means:
        /// only whether an extension is of a project type goes by them.
        var unlistedMembers: [String: [Declared]] = [:] {
            didSet { forgetNameWalks() }
        }
        /// The names in `unlistedMembers` with a type declared in an extension among them
        /// (`fitsEachAlone(_:from:)`), so asking costs no scan of a name's many hidden types.
        var unlistedNamesWithExtendedTypes: Set<String> = []
        /// Which modules each module loads, worked out once every declaration is recorded
        /// (`recordAliases(in:)`): a member that another module's extension adds is seen in the
        /// modules that load that one.
        var moduleLoads = ModuleLoads()

        /// A lookup of every type, extension and typealias in `items`, none of them drawn.
        init(of items: [SyntaxStructure] = []) {
            for item in items {
                guard let kind = item.kind, ElementKind.processable.contains(kind),
                      let name = item.fullName ?? item.name else { continue }
                record(Declared(item, kind: kind, nodeId: nil), named: name)
            }
            recordAliases(in: items)
        }

        mutating func record(_ declared: Declared, named name: String) {
            declaredForName[name, default: []].append(declared)
            if declared.isExtension {
                recordedExtensions.append((name, declared))
            } else {
                typesForName[name, default: []].append(declared)
                if let filePath = declared.rankScope.filePath {
                    typesForNameInFile[name, default: [:]][filePath, default: []].append(declared)
                }
                if declared.extended != nil { namesWithExtendedTypes.insert(name) }
                if name.contains(".") { namesPastFirstComponent.insert(String(name.drop { $0 != "." }.dropFirst())) }
                for file in [declared.scope.filePath, declared.rankScope.filePath].compactMap(\.self) {
                    filesOfName[name, default: []].insert(file)
                }
            }
            if declared.aliasTarget != nil {
                aliasNames.insert(name)
                aliasLastComponents.insert(InheritableNames.lastPart(of: name))
            }
            if declared.compositionParts != nil {
                compositionLastComponents.insert(InheritableNames.lastPart(of: name))
            }
            if !declared.isExtension {
                inheritableNames.record(declared, named: name)
            }
            recordForDeclaration[declared.declaration] = RecordedDeclaration(
                name: name, order: recordForDeclaration.count, declared: declared
            )
            if let module = declared.scope.module {
                modules.record(module)
            }
            enclosingTypes = EnclosingTypes()
            superclasses = EnclosingTypes()
            forgetNameWalks()
        }

        /// Starts what is kept of a name's lookup anew, as what it means may change with what is
        /// recorded: the starts, the types around writers, and each typealias's walk (`AliasWalks`).
        private mutating func forgetNameWalks() {
            nameStarts = NameStarts()
            enclosingLookups = EnclosingLookups()
            aliasTargets = AliasWalks()
            aliasNameTargets = AliasWalks()
            aliasSureNames = AliasWalks()
        }

        /// Every declaration recorded under `name`, types, typealiases and extensions, in
        /// recording order.
        func declarations(named name: String) -> [Declared] {
            declaredForName[name] ?? []
        }

        /// The type a name means where it is written, close to how Swift looks it up: the nearest
        /// (`DeclarationScope.nearest(among:scope:)`) of the types and typealiases visible there,
        /// drawn or hidden, and for a typealias the type it aliases, as seen from the alias;
        /// `nil` when there is none, only extensions or nothing, or when the alias names a type
        /// outside the diagram, as an alias of `[Int]` always does (#126). A typealias ranks with
        /// the types, so a module's own alias shadows an imported type of its name, as in Swift
        /// (#125). A name is never matched against node ids: an undeclared `Foo_1` must not land
        /// on the node issued `Foo_1` as the second declaration of `Foo`.
        func type(named name: String, from scope: Scope, depth: Int = 0, readingModules: Bool = true) -> Declared? {
            type(QualifiedName(name: name, root: .asWritten), from: scope, depth: depth, readingModules: readingModules)
        }

        /// `type(named:from:depth:readingModules:)` for a name whose root is known
        /// (`qualifiedName(ofWritten:from:)`).
        func type(_ name: QualifiedName, from scope: Scope, depth: Int = 0, readingModules: Bool = true) -> Declared? {
            nearestMatch(name, from: scope, depth: depth, readingModules: readingModules)
                .flatMap { aliased($0.declared, depth: depth, readingModules: readingModules) }
        }

        /// The name `written` comes to where it is written once every typealias it goes through is
        /// followed: `Dictionary` for `JSON` after `typealias JSON = [String: Int]`, and otherwise
        /// the name the declaration it means is recorded under — `written` itself, or `Foo` for a
        /// `ModA.Foo` read through its module, or with none, `written` through its first component's
        /// typealias (`spelledThroughStart(_:from:depth:)`). Two extensions of one type outside the
        /// diagram share this name however each spells the type. `readingModules: false` reads no
        /// module qualifier, for the text formats' supertype edges, which end on a name and so
        /// cannot tell ModA's `Foo` from another `Foo` (`TypeAliasResolver`). The root of `written`
        /// is already worked out (`qualifiedName(ofWritten:from:)`). Each typealias is followed at
        /// the same depth, in a loop, so a chain of any length runs to its end, and a cycle, which
        /// Swift rejects, ends where it comes back to one (`AliasChain`), on the name it came to
        /// there (#248). What a walk from each alias comes to is kept (`AliasWalks`), so writers
        /// along one chain walk it once; a cycle's is not, as it turns on where the walk came into it.
        func resolvedName(
            of written: QualifiedName, from writerScope: Scope, readingModules: Bool = true, depth: Int = 0
        ) -> String {
            guard depth < 8 else { return written.name }
            var (name, scope, chain) = (written, writerScope, AliasChain())
            var followed: [Declared] = []
            let resolved: String
            while true {
                guard let match = nearestMatch(name, from: scope, depth: depth, readingModules: readingModules) else {
                    resolved = spelledThroughStart(name, from: scope, depth: depth) ?? name.name
                    break
                }
                let alias = match.declared
                guard let target = alias.aliasTarget else {
                    resolved = match.name
                    break
                }
                // Sugar names the standard library's type, which no project type or alias shadows, or
                // a member path past it, kept as written (#126).
                guard !alias.isSugared else {
                    resolved = target
                    break
                }
                if let known = aliasNameTargets.entry(for: alias, depth: depth, readingModules: readingModules) {
                    resolved = known.value
                    break
                }
                guard chain.follow(alias) else { return name.name }
                followed.append(alias)
                scope = alias.scope
                name = qualifiedName(ofWritten: target, from: scope, depth: depth + 1, readingModules: readingModules)
            }
            for alias in followed {
                aliasNameTargets.record(resolved, for: alias, depth: depth, readingModules: readingModules)
            }
            return resolved
        }

        /// The name a type written as `name` in a declaration's inheritance clause is recorded
        /// under: `<enclosing>.<name>` for the innermost type around the declaration that has
        /// such a member (`DeclarationScope.enclosingTypes`), as Swift looks a name up, and
        /// `name` itself when none does. So `class Near: Base` in `enum Outer` means
        /// `Outer.Base`, even beside a top-level `Base` (#157). An enclosing class's inherited
        /// members are not looked in. Such a member is one of the enclosing types' root
        /// (`enclosingRoot(of:depth:)`): in `extension [Int]`, `Base` is a member of Swift's
        /// `Array` or a top-level `Base`, never one nested in a project `struct Array`. A member
        /// is looked for through a module only in a type the declaration's extension names through
        /// one, as `extension ModA.Foo` does: in `extension Settings` the name `Settings` is a
        /// type, even when a target is named `Settings` too. `depth` is the lookup's own, so a
        /// cycle of aliases through an extension ends at the guards of the lookups it goes through.
        func qualifiedName(
            ofWritten name: String, from scope: Scope, depth: Int = 0, readingModules: Bool = true
        ) -> QualifiedName {
            let asWritten = QualifiedName(name: name, root: .asWritten)
            var probes = scope.enclosingTypes.map { (enclosing: $0, name: "\($0).\(name)", isRecorded: false) }
            // An extension written through a typealias, `extension Crate` after
            // `typealias Crate = Outer`, sees the members recorded under its type's own name too.
            if let typeName = extendedTypeName(around: scope, depth: depth) {
                probes.append((typeName, "\(typeName).\(name)", true))
            }
            // Most supertypes, `Encodable` say, are no enclosing type's member. Working the root
            // out takes a lookup of the enclosing extension's type, so it waits for a name a type
            // is recorded under, one a module may be read in, or one a superclass may declare.
            let throughModule = { (probeName: String) in readingModules && mayReadModule(probeName) }
            guard probes.contains(where: {
                typesForName[$0.name] != nil || mayBeStartedMember($0.name, from: scope) || throughModule($0.name)
                    || mayBeInherited($0.name)
            }) else {
                return asWritten
            }
            let root = enclosingRoot(of: scope, depth: depth)
            let start = root == .projectType ? enclosingStart(of: scope, depth: depth) : nil
            return probes.lazy
                .map { probe in
                    let begun = probe.isRecorded || probe.enclosing == scope.enclosingTypes.last ? start : nil
                    let built = QualifiedName(name: probe.name, root: root, isRecorded: probe.isRecorded, start: begun)
                    return (probe, built)
                }
                .first { probe, qualified in
                    let meant = meansMember(qualified, from: scope, depth: depth, readingModules: readingModules)
                    if meant != .noDeclaration { return meant == .member }
                    // A recorded name's first component is a type, never a module qualifier.
                    guard !probe.isRecorded, throughModule(probe.name),
                          readsModule(probe.enclosing, from: scope, depth: depth)
                    else { return false }
                    return moduleMatch(named: probe.name, from: scope, depth: depth) != nil
                }?.1 ?? asWritten
        }

        /// The nearest of the types and typealiases named `name` that are visible from `scope`
        /// (`nearestDeclaration(_:from:depth:readingModules:)`), under the name a superclass's
        /// member is recorded under (`inheritedLookup(_:from:depth:readingModules:)`). With none, a
        /// name whose first component names a module means the rest of the name in that module
        /// (`moduleMatch`), unless it is a member path past sugar.
        func nearestMatch(
            _ written: QualifiedName, from scope: Scope, depth: Int, readingModules: Bool = true
        ) -> Match? {
            let name = started(written, from: scope, depth: depth)
            switch inheritedLookup(name, from: scope, depth: depth, readingModules: readingModules) {
            case .member(let inherited):
                return Match(declared: inherited, name: recordedName(of: inherited.declaration) ?? name.name)

            case .hidden:
                return nil

            case nil:
                break
            }
            if let nearest = ownNearest(name, from: scope, depth: depth) {
                return Match(declared: nearest, name: name.name)
            }
            guard readingModules, name.root != .outsideType else { return nil }
            return moduleMatch(named: name.name, from: scope, depth: depth)
        }

        /// `nearestMatch(_:from:depth:readingModules:)` for a name as written.
        func nearestMatch(
            named name: String, from scope: Scope, depth: Int, readingModules: Bool = true
        ) -> Match? {
            let written = QualifiedName(name: name, root: .asWritten)
            return nearestMatch(written, from: scope, depth: depth, readingModules: readingModules)
        }

        /// The member a superclass declares that `name` means (`inheritedLookup`), none for a hidden
        /// one, or else the nearest of the types and typealiases recorded under `name` that are
        /// visible from `scope` and that it can mean there (`fitting(_:for:from:depth:)`), unless a
        /// nested type the items do not list ranks nearer (`unlistedMemberShadows(_:named:from:depth:)`).
        func nearestDeclaration(
            _ written: QualifiedName, from scope: Scope, depth: Int, readingModules: Bool = true
        ) -> Declared? {
            let name = started(written, from: scope, depth: depth)
            switch inheritedLookup(name, from: scope, depth: depth, readingModules: readingModules) {
            case .member(let inherited): return inherited
            case .hidden: return nil
            case nil: return ownNearest(name, from: scope, depth: depth)
            }
        }

        /// `nearestDeclaration(_:from:depth:readingModules:)` without a superclass's members, for a
        /// name whose start is worked out (`started(_:from:depth:)`).
        private func ownNearest(_ name: QualifiedName, from scope: Scope, depth: Int) -> Declared? {
            let nearest = localNearest(name, from: scope, depth: depth)
                ?? scope.nearest(among: candidates(name, from: scope, depth: depth), scope: \.rankScope)
            guard let nearest, !unlistedMemberShadows(nearest, named: name, from: scope, depth: depth) else {
                return nil
            }
            return nearest
        }

        /// The nearest candidate when one ranks in `scope`'s own file, found without the rest:
        /// `DeclarationScope.nearest` picks the first visible such, under any of `name`'s spellings.
        /// A name built on the types around the writer that is not fitted alone takes it only when
        /// the rest cannot change that (`mayAnswerAlone(_:builtOnTypesAround:depth:)`).
        func localNearest(_ name: QualifiedName, from scope: Scope, depth: Int) -> Declared? {
            let fitsAlone = fitsEachAlone(name, from: scope)
            guard let filePath = scope.filePath, fitsAlone || name.root == .projectType else { return nil }
            let local = typesFirst(spellings(of: name).flatMap { typesForNameInFile[$0]?[filePath] ?? [] })
            guard !local.isEmpty else { return nil }
            let visible = local.filter { isVisible($0, from: scope, depth: depth) }
            guard let first = fitting(visible, for: name, from: scope, depth: depth).first else { return nil }
            return fitsAlone || mayAnswerAlone(first, builtOnTypesAround: scope, depth: depth) ? first : nil
        }

        /// The types and typealiases recorded under any of `name`'s spellings (`spellings(of:)`)
        /// that are visible from `scope` and that `name` can mean there (`enclosingCandidates`).
        func candidates(_ name: QualifiedName, from scope: Scope, depth: Int) -> [Declared] {
            enclosingCandidates(name, from: scope, depth: depth) {
                let visible = recorded(under: spellings(of: name)).filter { isVisible($0, from: scope, depth: depth) }
                return fitting(visible, for: name, from: scope, depth: depth)
            }
        }

        /// The types and typealiases recorded under any of `spellings`, types first.
        private func recorded(under spellings: [String]) -> [Declared] {
            guard spellings.count > 1 else { return spellings.first.flatMap { typesForName[$0] } ?? [] }
            return typesFirst(spellings.flatMap { typesForName[$0] ?? [] })
        }

        /// `declared` with its types before its typealiases, as they are recorded under one name, so
        /// a type still comes before a typealias among equals gathered under several.
        private func typesFirst(_ declared: [Declared]) -> [Declared] {
            declared.filter { $0.kind != .typealias } + declared.filter { $0.kind == .typealias }
        }
    }
}
