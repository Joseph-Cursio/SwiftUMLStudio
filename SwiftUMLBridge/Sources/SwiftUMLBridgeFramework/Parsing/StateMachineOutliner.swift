import SwiftSyntax

/// Writes the outlines of a file.
///
/// What is `private` or `fileprivate` is left out, as other files don't see it. A property is an exception, as
/// it can store the value of one that they do see.
struct StateMachineOutliner {
    private let includesHidden: Bool
    /// The type that the declaration being written is in. Empty at the top of the file.
    private var host: StateMachineOutline.Path = []
    private var declared: [StateMachineOutline.Path: [StateMachineOutline.Declared]] = [:]
    private var properties: [StateMachineOutline.Path: [StateMachineOutline.Property]] = [:]

    private init(includesHidden: Bool) {
        self.includesHidden = includesHidden
    }

    /// The outlines of `file`. With `includesHidden` they are what the file itself sees.
    static func outlines(of file: SourceFileSyntax, includesHidden: Bool = false) -> [StateMachineOutline] {
        var clauseCount = 0
        return outlines(of: file.statements, in: [], includesHidden: includesHidden, clauseCount: &clauseCount)
    }

    private static func outlines(
        of statements: CodeBlockItemListSyntax,
        in clauses: [StateMachineOutline.Clause],
        includesHidden: Bool,
        clauseCount: inout Int
    ) -> [StateMachineOutline] {
        var outlines: [StateMachineOutline] = []
        for statement in statements {
            guard case .decl(let decl) = statement.item else { continue }
            if let ifConfig = decl.as(IfConfigDeclSyntax.self) {
                for clause in ifConfig.clauses {
                    guard case .statements(let nested)? = clause.elements else { continue }
                    clauseCount += 1
                    let inner = StateMachineOutline.Clause(index: clauseCount, condition: conditionText(of: clause))
                    outlines += Self.outlines(
                        of: nested, in: clauses + [inner], includesHidden: includesHidden, clauseCount: &clauseCount
                    )
                }
                continue
            }
            var outliner = Self(includesHidden: includesHidden)
            // An extension with only functions tells nothing.
            guard !decl.is(VariableDeclSyntax.self), let text = outliner.text(of: decl),
                  !outliner.declared.isEmpty || !outliner.properties.isEmpty else { continue }
            outlines.append(StateMachineOutline(
                clauses: clauses, text: text, declared: outliner.declared, properties: outliner.properties
            ))
        }
        return outlines
    }

    private static func conditionText(of clause: IfConfigClauseSyntax) -> String {
        clause.condition?.singleLineDescription ?? "true"
    }

    // MARK: - Texts

    /// `decl` without its code. Nil if it says nothing of a type or property, or other files don't see it.
    private mutating func text(of decl: DeclSyntax) -> String? {
        if let ifConfig = decl.as(IfConfigDeclSyntax.self) { return text(of: ifConfig) }
        if let variable = decl.as(VariableDeclSyntax.self) { return text(of: variable) }
        let modifiers = decl.asProtocol((any WithModifiersSyntax).self)?.modifiers
        let isHidden = !includesHidden && modifiers?.isHiddenFromOtherFiles == true
        if let node = decl.as(ExtensionDeclSyntax.self) { return text(of: node, onlyProperties: isHidden) }
        guard !isHidden else { return nil }

        let access = modifiers?.accessFromOtherFiles ?? .internal
        if let alias = decl.as(TypeAliasDeclSyntax.self) { return text(of: alias, access: access) }
        if let associated = decl.as(AssociatedTypeDeclSyntax.self) { return "associatedtype \(associated.name.text)" }
        if let cases = decl.as(EnumCaseDeclSyntax.self) { return "case \(cases.elements.trimmedDescription)" }
        guard let type = decl.asProtocol((any DeclGroupSyntax).self),
              let named = decl.asProtocol((any NamedDeclSyntax).self) else { return nil }
        return text(of: type, named: named.name, access: access)
    }

    private mutating func text(of alias: TypeAliasDeclSyntax, access: ElementAccessibility) -> String {
        let path = host + [alias.name.canonicalName]
        // One with parameters isn't followed.
        let aliased = alias.genericParameterClause == nil ? alias.initializer.value.writtenType?.names : nil
        declared[path, default: []].append(StateMachineOutline.Declared(access: access, aliased: aliased ?? []))
        return "typealias \(alias.name.text)\(alias.genericParameterClause?.trimmedDescription ?? "")"
            + " = \(alias.initializer.value.trimmedDescription)"
    }

    private mutating func text(of node: ExtensionDeclSyntax, onlyProperties: Bool) -> String? {
        guard let names = node.extendedType.writtenType?.names else { return nil }
        let outside = host
        host = names
        defer { host = outside }
        let members = onlyProperties
            ? node.memberBlock.members.filter { $0.decl.is(VariableDeclSyntax.self) } : node.memberBlock.members
        return "extension \(node.extendedType.trimmedDescription) {\n\(text(of: members))\n}"
    }

    private mutating func text(
        of type: any DeclGroupSyntax, named name: TokenSyntax, access: ElementAccessibility
    ) -> String {
        let outside = host
        host.append(name.canonicalName)
        defer { host = outside }
        let parameters = type.asProtocol((any WithGenericParametersSyntax).self)?.genericParameterClause
        let members = type.memberBlock.members.declarationsInEveryClause
        let associated = members.compactMap { $0.as(AssociatedTypeDeclSyntax.self)?.name.canonicalName }
        let elements = members.flatMap { $0.as(EnumCaseDeclSyntax.self)?.elements.map(\.self) ?? [] }
        let inherited = type.is(ClassDeclSyntax.self) ? type.inheritanceClause?.inheritedTypes.first : nil
        declared[host, default: []].append(StateMachineOutline.Declared(
            access: access,
            hasStates: !elements.isEmpty && elements.allSatisfy { $0.parameterClause == nil },
            placeholders: Set((parameters?.parameters.map(\.name.canonicalName) ?? []) + associated),
            inherited: inherited?.type.conformedTypes.compactMap { $0.writtenType?.names } ?? []
        ))
        return "\(type.introducer.text) \(name.text)\(parameters?.trimmedDescription ?? "")"
            + "\(type.inheritanceClause?.trimmedDescription ?? "") {\n\(text(of: type.memberBlock.members))\n}"
    }

    private mutating func text(of members: MemberBlockItemListSyntax) -> String {
        members.compactMap { text(of: $0.decl) }.joined(separator: "\n")
    }

    private mutating func text(of ifConfig: IfConfigDeclSyntax) -> String? {
        var texts: [String] = []
        for clause in ifConfig.clauses {
            guard case .decls(let members)? = clause.elements else { continue }
            let text = text(of: members)
            // Each in an `#if` of its own says as much, as every clause is read.
            if !text.isEmpty { texts.append("#if \(Self.conditionText(of: clause))\n\(text)\n#endif") }
        }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    // MARK: - Properties

    private mutating func text(of variable: VariableDeclSyntax) -> String? {
        let isStatic = variable.modifiers.contains { ["static", "class"].contains($0.name.text) }
        let texts = variable.bindings.compactMap { binding -> String? in
            guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier else { return nil }
            var text = "\(isStatic ? "static " : "")var \(name.text)"
            // A longer value can't be read as a case, so it isn't needed.
            let value = binding.initializer?.value.as(MemberAccessExprSyntax.self)
            if let annotation = binding.typeAnnotation { text += ": \(annotation.type.trimmedDescription)" }
            if let value { text += " = \(value.trimmedDescription)" }
            text += accessors(of: binding)
            let type = binding.typeAnnotation.map(\.type.writtenType) ?? value?.base?.writtenType
            properties[host + [name.canonicalName], default: []].append(StateMachineOutline.Property(
                type: type?.names,
                stores: binding.accessorBlock.flatMap { AccessedNames(in: $0) }?.storing ?? []
            ))
            return text
        }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    /// The accessors that say which other property stores the value. A property that no function can assign
    /// needs none.
    private func accessors(of binding: PatternBindingSyntax) -> String {
        guard let block = binding.accessorBlock else { return "" }
        guard case .accessors(let list) = block.accessors else { return " { get }" }
        let names = Set(list.map(\.accessorSpecifier.text))
        if names.isSubset(of: ["willSet", "didSet"]) { return "" }
        return names.isSubset(of: ["get", "_read"]) ? " { get }" : " \(block.trimmedDescription)"
    }
}

private extension DeclModifierListSyntax {
    var isHiddenFromOtherFiles: Bool {
        contains { $0.detail == nil && ["private", "fileprivate"].contains($0.name.text) }
    }

    /// The access level, if it isn't one that hides the declaration.
    var accessFromOtherFiles: ElementAccessibility {
        for modifier in self {
            switch modifier.name.tokenKind {
            case .keyword(.open): return .open

            case .keyword(.public): return .public

            case .keyword(.package): return .package

            default: continue
            }
        }
        return .internal
    }
}
