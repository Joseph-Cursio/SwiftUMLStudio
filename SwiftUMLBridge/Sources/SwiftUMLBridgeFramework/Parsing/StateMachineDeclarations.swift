import SwiftSyntax

/// One declaration of a property.
private struct StateMachineMember {
    let hostName: String
    let type: DeclaredTypes.StateType
    let typeInferred: Bool
    /// What its accessors name, if it is computed.
    let accessedNames: AccessedNames?
    /// What is written after its `=`.
    let initialValue: ExprSyntax?
    /// Whether the type has it, and not each value of the type.
    let isStatic: Bool
}

struct StateMachinePropertyInfo {
    let name: String
    /// The name to show for the type that has the property: its own, or if an extension declares the
    /// property, the one that is written with.
    let hostName: String
    /// The property's enum.
    let stateType: DeclaredTypes.Path
    /// Whether the file says for certain that it is this enum, and not only one with its name.
    let isCertain: Bool
    /// True when the type came from the initializer fallback rather than an explicit annotation.
    let typeInferred: Bool
}

/// Collects the properties of a file that can hold the state of a state machine, each with its enum.
///
/// It is walked before `StateMachineExtractor`, which has to know a property's enum to tell
/// `Phase.running` from `other.phase` (#318), wherever in the file either is declared.
final class StateMachineDeclarations: SyntaxVisitor {
    let types: DeclaredTypes

    /// The properties of each type by name, each with its declarations. There can be several: one for each
    /// clause of an `#if`, or a static one as well.
    private var members: [DeclaredTypes.Path: [String: [StateMachineMember]]] = [:]

    /// The names of the variables inside each initializer, accessor and closure that is a member of a type.
    private var localNames: [SyntaxIdentifier: Set<String>] = [:]

    /// The type that the last variable with each name is written with, by what its host is called there.
    ///
    /// It is what properties were known by before their types were looked up, and it still is where the
    /// file doesn't say for certain what a property's type is. So it is kept as it was: a variable of an
    /// initializer or accessor counts too, and two types with one name are one.
    private var lastWrittenTypes: [String: [String: (name: String, isInferred: Bool)]] = [:]

    /// The names of Swift's own functions for printing that the file gives to something else, such as a
    /// function, a parameter or a closure.
    private(set) var redeclaredPrints: Set<String> = []

    private var functionDepth = 0

    init(in file: SourceFileSyntax) {
        types = DeclaredTypes(in: file)
        super.init(viewMode: .sourceAccurate)
        walk(file)
    }

    // MARK: - Property declarations

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let host = types.path(around: node), let hostName = types.shownName(around: node) else {
            return .visitChildren
        }
        // Not the variables inside functions.
        guard functionDepth == 0 else { return .visitChildren }

        for binding in node.bindings {
            guard let identifierPattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                continue
            }
            let name = identifierPattern.identifier.canonicalName
            let isInferred = binding.typeAnnotation == nil
            let typeName = binding.typeAnnotation?.type.canonicalDescription
                ?? Self.inferTypeFromInitializer(binding.initializer?.value)
            if let typeName {
                lastWrittenTypes[hostName, default: [:]][name] = (typeName, isInferred)
            }
            if node.parent?.is(MemberBlockItemSyntax.self) == true {
                members[host, default: [:]][name, default: []].append(StateMachineMember(
                    hostName: hostName, type: stateType(of: binding),
                    typeInferred: isInferred,
                    accessedNames: binding.accessorBlock.flatMap { AccessedNames(in: $0) },
                    initialValue: binding.initializer?.value,
                    isStatic: node.modifiers.contains { ["static", "class"].contains($0.name.text) }
                ))
            } else if let member = Self.member(around: node) {
                localNames[member, default: []].insert(name)
            }
        }
        return .visitChildren
    }

    private func stateType(of binding: PatternBindingSyntax) -> DeclaredTypes.StateType {
        if let annotation = binding.typeAnnotation {
            return annotation.type.writtenType.map { types.stateType(of: $0.names, seenFrom: binding) } ?? .unknown
        }
        // Without an annotation, `@State var state = Light.red` still says what the type is, if `red` is a
        // case and not a constant of another type.
        guard let value = binding.initializer?.value.as(MemberAccessExprSyntax.self),
              let names = value.base?.writtenType?.names else { return .unknown }
        let type = types.stateType(of: names, seenFrom: binding)
        guard case .states(let path) = type else { return type }
        return types.states(of: path)?.contains(value.declName.baseName.memberReferenceName) == true ? type : .unknown
    }

    /// Infer a type name from an initializer expression like `Light.red` → `"Light"`.
    private static func inferTypeFromInitializer(_ expr: ExprSyntax?) -> String? {
        guard let base = expr?.as(MemberAccessExprSyntax.self)?.base?.as(DeclReferenceExprSyntax.self) else {
            return nil
        }
        let name = base.baseName.canonicalName
        return name.first?.isUppercase == true ? name : nil
    }

    /// The member of a type that `node` is in.
    private static func member(around node: some SyntaxProtocol) -> SyntaxIdentifier? {
        sequence(first: Syntax(node), next: \.parent).first { $0.is(MemberBlockItemSyntax.self) }?.id
    }

    // MARK: - Function declarations

    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        functionDepth += 1
        return .visitChildren
    }
    override func visitPost(_: FunctionDeclSyntax) { functionDepth -= 1 }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if let name = token.identifier?.name, LocalVariables.prints.contains(name),
           token.parent?.is(DeclReferenceExprSyntax.self) != true {
            redeclaredPrints.insert(name)
        }
        return .visitChildren
    }

    // MARK: - Lookup

    /// The `property` of the type around `node`, if it can hold a state.
    func property(_ name: String, seenFrom node: some SyntaxProtocol) -> StateMachinePropertyInfo? {
        // A function inside an initializer that has a variable with the name may mean that one.
        let isLocal = Self.member(around: node).flatMap { localNames[$0]?.contains(name) } ?? false
        let declared = isLocal ? [] : types.path(around: node).flatMap { members[$0]?[name] } ?? []
        if let last = declared.last, last.type != .unknown, declared.allSatisfy({ $0.type == last.type }) {
            guard case .states(let path) = last.type else { return nil }
            // An extension that has a static one may write the host with another name.
            let ownName = types.path(around: node)?.last
            let hostName = declared.contains { $0.hostName == ownName } ? ownName : nil
            return StateMachinePropertyInfo(
                name: name, hostName: hostName ?? last.hostName,
                stateType: path, isCertain: true, typeInferred: last.typeInferred
            )
        }
        guard let hostName = types.shownName(around: node), let written = lastWrittenTypes[hostName]?[name],
              let path = types.lastEnum(named: written.name) else { return nil }
        return StateMachinePropertyInfo(
            name: name, hostName: hostName, stateType: path, isCertain: false, typeInferred: written.isInferred
        )
    }

    /// What the accessors of `property` name, and those of the computed properties that they name.
    func accessedNames(of property: String, in host: DeclaredTypes.Path) -> AccessedNames? {
        guard var result = ownAccessedNames(of: property, in: host) else { return nil }
        var seen: Set<String> = [property]
        var names = result.names
        while let name = names.popFirst() {
            guard seen.insert(name).inserted, let more = ownAccessedNames(of: name, in: host) else { continue }
            result = result.union(more)
            names.formUnion(more.names)
        }
        return result
    }

    private func ownAccessedNames(of property: String, in host: DeclaredTypes.Path) -> AccessedNames? {
        // It can be computed in only one clause of an `#if`.
        members[host]?[property]?.compactMap(\.accessedNames).reduce(nil) { $0?.union($1) ?? $1 }
    }

    /// The cases that the property of the type at `host` is declared with (#319). There can be several, as in
    /// another clause of an `#if` it can start as another. Empty if none can be read, such as when an
    /// initializer sets it.
    ///
    /// A computed property starts as the one that stores its value.
    func initialCases(of info: StateMachinePropertyInfo, in host: DeclaredTypes.Path) -> [String] {
        declaredCases(of: info.name, in: host, as: info, path: []) ?? []
    }

    /// The cases that `property`, which is `info` or stores its value, is declared with. Nil if its value is
    /// only stored in those of `path`, the properties that lead here.
    private func declaredCases(
        of property: String,
        in host: DeclaredTypes.Path,
        as info: StateMachinePropertyInfo,
        path: Set<String>
    ) -> [String]? {
        let declared = (members[host]?[property] ?? []).filter {
            // `Phase?` is unknown too.
            $0.type == .states(info.stateType) || $0.type == .unknown
        }
        guard !declared.isEmpty else { return [] }
        // One that is static only has the same name.
        let ofValues = declared.filter { !$0.isStatic }
        let found = (ofValues.isEmpty ? declared : ofValues).compactMap { member -> [String]? in
            if member.initialValue == nil, let accessedNames = member.accessedNames {
                return storedCases(of: accessedNames, in: host, as: info, path: path.union([property]))
            }
            let name = member.initialValue.flatMap { enumCase(from: $0, for: info.name) }
            return [name].compactMap(\.self).filter { types.states(of: info.stateType)?.contains($0) == true }
        }
        return found.isEmpty ? nil : found.flatMap(\.self).withoutRepeats()
    }

    /// The cases that the properties which store a computed one's value are declared with. Empty if that
    /// isn't known: one can't be read, or they don't agree. Nil if there are only those of `path`.
    private func storedCases(
        of accessedNames: AccessedNames,
        in host: DeclaredTypes.Path,
        as info: StateMachinePropertyInfo,
        path: Set<String>
    ) -> [String]? {
        // `_phase` is also the wrapper of `phase`.
        let stores = Set(accessedNames.storing.compactMap { name in
            [name, String(name.drop { "_$".contains($0) })].first { members[host]?[$0] != nil }
        })
        guard !stores.isEmpty else { return [] }
        let found = stores.subtracting(path).sorted().compactMap {
            declaredCases(of: $0, in: host, as: info, path: path)
        }
        guard let first = found.first else { return nil }
        return found.allSatisfy { Set($0) == Set(first) } ? first : []
    }

    /// The enum case that `expr` names, as a value of `property`: `.running`, or
    /// `Phase.running` if `Phase` is the property's enum and has that case.
    func enumCase(from expr: ExprSyntax, for property: String) -> String? {
        guard let memberAccess = expr.as(MemberAccessExprSyntax.self) else { return nil }
        let name = memberAccess.declName.baseName.memberReferenceName
        guard let base = memberAccess.base else { return name }
        guard let info = self.property(property, seenFrom: expr),
              types.states(of: info.stateType)?.contains(name) == true else { return nil }
        let names = base.writtenType?.names
        if let path = names.flatMap({ types.meaning(of: $0, seenFrom: expr).path }), info.isCertain {
            return path == info.stateType ? name : nil
        }
        // One that isn't found may start with the module or a value: `type(of: self).Phase.running`.
        let ownName = base.as(MemberAccessExprSyntax.self)?.declName.baseName.memberReferenceName ?? names?.last
        return ownName == info.stateType.last ? name : nil
    }
}
