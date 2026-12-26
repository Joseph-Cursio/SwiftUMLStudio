import SwiftSyntax

/// What one or more declarations of a type say of it.
private struct Declaration {
    /// The cases of an enum, in order. Empty for any other type.
    var cases: [String] = []
    /// Whether some case of the enum has associated values.
    var hasPayload = false
    /// How many of the declarations are of an enum with cases.
    var enumCount = 0
    var isProtocol = false
    /// Whether it can have members that aren't known here: another file declares it, or it is a protocol
    /// that inherits from others.
    var isOpen = false
    /// Whether it is a generic parameter. Subclasses don't have it.
    var isParameter = false
    /// Whether what it stands for isn't told: a generic parameter, an associated type or a typealias with
    /// parameters.
    var isPlaceholder = false
    /// Whether it is written `private`, so only the type that has it sees it.
    var isPrivate = false
    /// The `#if` clause that each declaration is directly in, or nil for one outside any.
    var clauses: [SyntaxIdentifier?] = []
    /// The type a typealias is for, one for each declaration.
    var aliased: [TypeSyntax] = []
    /// What is written first after the name of a class, which may be its superclass, with `A & B` split.
    var inherited: [[TypeSyntax]] = []

    /// Adds what `other` says of the same type.
    mutating func add(_ other: Self) {
        cases = (cases + other.cases).withoutRepeats()
        hasPayload = hasPayload || other.hasPayload
        enumCount += other.enumCount
        isProtocol = isProtocol || other.isProtocol
        isOpen = isOpen || other.isOpen
        isParameter = isParameter || other.isParameter
        isPlaceholder = isPlaceholder || other.isPlaceholder
        isPrivate = isPrivate && other.isPrivate
        clauses += other.clauses
        aliased += other.aliased
        inherited += other.inherited
    }
}

/// The types that a file declares, and those of other files that it uses, each by its path: the names of the
/// types around it, then its own. `Upload.State` and `Player.State` are two types, though both are `State`
/// where they are used (#312).
///
/// A name is looked up as Swift does it: in each type and body around it, from the innermost out, and in their
/// superclasses. Only the file and the outlines given with it are read, so often it can't be said for certain
/// what a name means. Then only `lastEnum(named:)` is left.
final class DeclaredTypes: SyntaxVisitor {
    typealias Path = [String]

    /// What a name means.
    enum Meaning: Equatable {
        case type(Path)
        /// Something that isn't told in what is read.
        case unknown
        /// Nothing that is declared in what is read.
        case nothing

        var path: Path? {
            if case .type(let path) = self { path } else { nil }
        }
    }

    /// Which states a property of some type has.
    enum StateType: Equatable {
        /// The cases of the enum at the path.
        case states(Path)
        /// None: the type is declared here, and isn't an enum whose cases can be states.
        case noStates
        /// What is read doesn't tell.
        case unknown
    }

    private var declarations: [Path: Declaration] = [:]
    /// The path of each type declaration and extension, and one for each body that declares a type.
    private var paths: [SyntaxIdentifier: Path] = [:]
    /// The extensions that aren't read yet, each with the names its type is written with.
    private var extensions: [(node: ExtensionDeclSyntax, names: [String])] = []
    private var enums: [(path: Path, node: EnumDeclSyntax)] = []
    /// The last enum in the file with each name, of those whose cases can be states.
    private var enumsByName: [String: Path] = [:]
    /// What each typealias and each superclass turned out to be.
    private var resolved: [SyntaxIdentifier: Meaning] = [:]

    /// `outlines` are of what `file` uses from other files (#320).
    init(in file: SourceFileSyntax, with outlines: [SourceFileSyntax] = []) {
        super.init(viewMode: .sourceAccurate)
        for tree in outlines + [file] { walk(tree) }
        readExtensions()
        let inOrder = enums.sorted { $0.node.position < $1.node.position }
        // Those of `file` last, so that they are the ones found by name.
        let ofFile = inOrder.filter { $0.node.root.id == file.id }
        for (path, _) in inOrder + ofFile where states(of: path) != nil { enumsByName[path.last ?? ""] = path }
    }

    // MARK: - Lookup

    /// The path of the type or extension declaration nearest around `node`.
    func path(around node: some SyntaxProtocol) -> Path? {
        node.enclosingTypeDeclaration.flatMap { paths[$0.id] }
    }

    /// What the type or extension declaration nearest around `node` calls the type: its own name, or for
    /// an extension the name as written.
    func shownName(around node: some SyntaxProtocol) -> String? {
        let declaration = node.enclosingTypeDeclaration
        return declaration?.as(ExtensionDeclSyntax.self)?.shownName ?? declaration.flatMap { paths[$0.id]?.last }
    }

    /// The cases of the enum at `path`, if it is one whose cases can be states: a case with
    /// associated values rules it out.
    func states(of path: Path) -> [String]? {
        guard let declaration = declarations[path], !declaration.cases.isEmpty, !declaration.hasPayload else {
            return nil
        }
        return declaration.cases
    }

    /// The states that a property of the type written as `names` has where `node` is, if that is certain.
    func stateType(of names: [String], seenFrom node: some SyntaxProtocol) -> StateType {
        guard let path = meaning(of: names, seenFrom: node).path, let declaration = declarations[path] else {
            return .unknown
        }
        // One that only an extension names, `extension Job.State`, can be an enum that `Job` inherits.
        guard states(of: path) != nil else { return declaration.isOpen ? .unknown : .noStates }
        // In another clause of an `#if` it can be a type that is no enum.
        return declaration.enumCount == declaration.clauses.count ? .states(path) : .unknown
    }

    /// Whether the type at `path` is certain to be an enum with a case called `name`, with or without
    /// associated values.
    func isCase(_ name: String, of path: Path) -> Bool {
        isEnum(path) && declarations[path]?.cases.contains(name) == true
    }

    /// Whether the type at `path` is certain to be an enum.
    func isEnum(_ path: Path) -> Bool {
        declarations[path].map { $0.enumCount > 0 && $0.enumCount == $0.clauses.count } ?? false
    }

    /// Whether the type at `path` is one that is only extended here, as `Date` is in `extension Date`.
    func isOnlyExtended(_ path: Path) -> Bool {
        declarations[path].map { $0.isOpen && !$0.isProtocol } ?? false
    }

    /// The last enum in the file that is called `name`, of those whose cases can be states.
    func lastEnum(named name: String) -> Path? { enumsByName[name] }

    /// What `names` mean where `node` is: `["Flow", "Phase"]` for `Flow.Phase`.
    func meaning(of names: [String], seenFrom node: some SyntaxProtocol) -> Meaning {
        guard let first = names.first else { return .nothing }
        var found = first == "Self" ? path(around: node).map(Meaning.type) ?? .nothing : .nothing
        for ancestor in sequence(first: Syntax(node), next: \.parent) where found == .nothing {
            guard let scope = ancestor.is(SourceFileSyntax.self) ? [] : paths[ancestor.id] else { continue }
            found = member(first, of: scope, seenFrom: Syntax(node), isQualified: false)
            // `extension Outer.Job` sees the generic parameters of `Outer` too.
            let isOuterParameter = ancestor.is(ExtensionDeclSyntax.self) && scope.indices.dropFirst().contains {
                declarations[scope.prefix($0) + [first]]?.isParameter == true
            }
            if found == .nothing, isOuterParameter { found = .unknown }
        }
        for name in names.dropFirst() {
            guard case .type(let outer) = found else { return found }
            found = member(name, of: outer, seenFrom: Syntax(node), isQualified: true)
        }
        return found
    }

    /// The type `name` declared in the type at `path`, or in a superclass of it. `isQualified` if it is
    /// written after the type, where a generic parameter can't be.
    private func member(_ name: String, of path: Path, seenFrom node: Syntax, isQualified: Bool) -> Meaning {
        var visited: Set<Path> = []
        var owner = path
        while visited.insert(owner).inserted {
            let found = owner + [name]
            let isInherited = owner != path
            if let declaration = declarations[found], !declaration.isPrivate || isInside(node, owner),
               !((isInherited || isQualified) && declaration.isParameter) {
                return meaning(of: declaration, at: found, seenFrom: node)
            }
            guard let declaration = declarations[owner] else { return .nothing }
            if !isInherited, declaration.isOpen || declaration.isPlaceholder || !declaration.aliased.isEmpty {
                return .unknown
            }
            switch superclass(of: declaration) {
            case .type(let next): owner = next

            case .unknown: return .unknown

            case .nothing: return .nothing
            }
        }
        return .nothing
    }

    /// Whether `node` is in a declaration or extension of the type at `path`, and so sees what is private in
    /// it. All of the file sees what is private at its top.
    private func isInside(_ node: Syntax, _ path: Path) -> Bool {
        path.isEmpty || sequence(first: node, next: \.parent).contains { paths[$0.id] == path }
    }

    private func meaning(of declaration: Declaration, at path: Path, seenFrom node: Syntax) -> Meaning {
        // One in a single clause of an `#if` isn't there without it, so outside the clause the name must
        // mean something else as well.
        let isSure = declaration.clauses.count > 1 || declaration.clauses.contains { clause in
            clause == nil || sequence(first: node, next: \.parent).contains { $0.id == clause }
        }
        guard isSure, !declaration.isPlaceholder else { return .unknown }
        guard let aliased = declaration.aliased.first else { return .type(path) }
        guard declaration.clauses.count == 1, let known = resolve(aliased).path else { return .unknown }
        return .type(known)
    }

    /// The superclass of a class. It is `nothing` if what is written there isn't declared in this file, as
    /// it is mostly a protocol or a class with no type of that name.
    private func superclass(of declaration: Declaration) -> Meaning {
        guard let types = declaration.inherited.first else { return .nothing }
        guard declaration.clauses.count == 1 else { return .unknown }
        for type in types {
            switch resolve(type) {
            case .type(let path):
                if declarations[path]?.isProtocol == false { return .type(path) }

            case .unknown: return .unknown

            // `Kit.Base` can be this file's `Base` with its module, or another.
            case .nothing: if type.writtenType?.names.count != 1 { return .unknown }
            }
        }
        return .nothing
    }

    /// What `type`, written in a typealias or after the name of a class, means there.
    private func resolve(_ type: TypeSyntax) -> Meaning {
        if let known = resolved[type.id] { return known }
        // `typealias Phase = Phase` would come back here.
        resolved[type.id] = .unknown
        // The name is looked up from outside the declaration that has it.
        let declaration = sequence(first: Syntax(type), next: \.parent).first {
            $0.is(ClassDeclSyntax.self) || $0.is(TypeAliasDeclSyntax.self)
        }
        guard let names = type.writtenType?.names, let outside = declaration?.parent else { return .unknown }
        let found = meaning(of: names, seenFrom: outside)
        resolved[type.id] = found
        return found
    }

    // MARK: - Collecting

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        let inherited = node.inheritanceClause?.inheritedTypes.first?.type.conformedTypes
        declare(node, as: Declaration(inherited: inherited.map { [$0] } ?? []))
        return .visitChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node)
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node)
        return .visitChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, as: Declaration(isProtocol: true, isOpen: node.inheritanceClause != nil))
        return .visitChildren
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        var declaration = Declaration()
        // Cases inside `#if` are read in every clause, so a case with associated values in any
        // clause rejects the enum, and a case declared in more than one clause is one state (#135).
        for member in node.memberBlock.members.declarationsInEveryClause {
            for element in member.as(EnumCaseDeclSyntax.self)?.elements ?? [] {
                if element.parameterClause != nil { declaration.hasPayload = true }
                declaration.cases.append(element.name.canonicalName)
            }
        }
        declaration.enumCount = declaration.cases.isEmpty ? 0 : 1
        declare(node, as: declaration)
        if let path = paths[node.id] { enums.append((path, node)) }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, as: Declaration(
            isPlaceholder: node.genericParameterClause != nil, aliased: [node.initializer.value]
        ))
        return .skipChildren
    }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, as: Declaration(isPlaceholder: true))
        return .skipChildren
    }

    override func visit(_ node: GenericParameterSyntax) -> SyntaxVisitorContinueKind {
        // Of a type, as its declaration is around it. A function's is visible only in the function.
        if node.parent?.parent?.parent?.isProtocol(DeclGroupSyntax.self) == true {
            let parameter = Declaration(isParameter: true, isPlaceholder: true)
            add(parameter, at: scope(around: node) + [node.name.canonicalName])
        }
        return .skipChildren
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        extensions.append((node, node.extendedType.writtenType?.names ?? [node.shownName]))
        return .skipChildren
    }

    /// Declares what is in the extensions, each in the type it is of, which may itself be declared in
    /// another extension.
    private func readExtensions() {
        while !extensions.isEmpty {
            // Those with fewer names first, as `extension A` may declare the type in `extension A.B`.
            let waiting = extensions.enumerated()
                .sorted { ($0.element.names.count, $0.offset) < ($1.element.names.count, $1.offset) }
                .map(\.element)
            extensions = waiting.filter { node, names in
                guard let found = meaning(of: names, seenFrom: node).path else { return true }
                read(node, as: found)
                return false
            }
            guard extensions.count == waiting.count else { continue }
            // The rest are of types that this file doesn't declare, or are nested in one.
            extensions = []
            for (node, names) in waiting {
                let path = meaning(of: names, seenFrom: node).path ?? names
                for length in 1...path.count where declarations[Array(path.prefix(length))] == nil {
                    declarations[Array(path.prefix(length))] = Declaration(isOpen: true, clauses: [nil])
                }
                read(node, as: path)
            }
        }
    }

    private func read(_ node: ExtensionDeclSyntax, as path: Path) {
        paths[node.id] = path
        let known = declarations.count
        walk(node.memberBlock)
        // What wasn't found before may be now.
        if declarations.count != known { resolved = [:] }
    }

    private func declare(
        _ node: some NamedDeclSyntax & WithModifiersSyntax, as declaration: Declaration = Declaration()
    ) {
        let path = scope(around: node) + [node.name.canonicalName]
        paths[node.id] = path
        var declaration = declaration
        declaration.isPrivate = node.modifiers.contains { $0.name.tokenKind == .keyword(.private) }
        declaration.clauses = [
            sequence(first: Syntax(node), next: \.parent).first { $0.is(IfConfigClauseSyntax.self) }?.id
        ]
        add(declaration, at: path)
    }

    /// Adds `declaration` to what is declared at `path`. A type can be declared once in each clause of
    /// an `#if`, and all of them count.
    private func add(_ declaration: Declaration, at path: Path) {
        guard var known = declarations[path] else {
            var first = declaration
            first.cases = declaration.cases.withoutRepeats()
            declarations[path] = first
            return
        }
        known.add(declaration)
        declarations[path] = known
    }

    /// The path of the type or body that a type declared at `node` is in. Empty for the file itself.
    private func scope(around node: some SyntaxProtocol) -> Path {
        for ancestor in sequence(first: Syntax(node), next: \.parent).dropFirst() {
            if let path = paths[ancestor.id] { return path }
            guard let statements = ancestor.as(CodeBlockItemListSyntax.self), let parent = statements.parent,
                  !parent.is(SourceFileSyntax.self), !parent.is(IfConfigClauseSyntax.self) else { continue }
            // No type is named so, and `hostFullName` leaves it out.
            let path = ["{\(statements.position.utf8Offset)}"]
            paths[ancestor.id] = path
            return path
        }
        return []
    }
}

extension ExtensionDeclSyntax {
    /// The name of the type as this extension writes it, for a diagram: `Flow.Job`.
    var shownName: String {
        extendedType.extendedTypeName ?? extendedType.canonicalDescription
    }
}
