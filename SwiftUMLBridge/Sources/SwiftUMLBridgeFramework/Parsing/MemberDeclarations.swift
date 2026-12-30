import SwiftLexicalLookup
import SwiftSyntax

/// Where one member of a type declares names, as parameters or in its code.
final class MemberDeclarations: SyntaxVisitor {
    /// A place where a name means the same as anywhere else in the same statements, after as many
    /// declarations of it.
    private struct Place: Hashable {
        let name: String
        let statements: SyntaxIdentifier
        let declarationsBefore: Int
    }

    /// The most lookups for one member. After that, names are taken for members.
    private static let mostLookups = 200

    private var declarations: [String: [Syntax]] = [:]
    private var known: [Place: Syntax?] = [:]
    private var lookupCount = 0
    private var conditional: [String: [ConditionalVariable]] = [:]

    /// Whether names are now taken for members without looking them up.
    var hasGivenUp: Bool { lookupCount > Self.mostLookups }

    init(in member: Syntax) {
        super.init(viewMode: .sourceAccurate)
        walk(member)
    }

    /// Whether any part of the member declares `name`.
    func declares(_ name: Identifier) -> Bool { declarations[name.name] != nil }

    func declaration(of name: Identifier, at node: Syntax) -> Syntax? {
        guard let all = declarations[name.name], let first = all.first else { return nil }
        if all.count == 1, first.isParameter {
            return first.isDeclared(at: node) ? first : nil
        }
        // One in the statement itself can be there for a part of it, as in `let phase = phase`.
        let ancestors = sequence(first: node, next: \.parent)
        guard let item = ancestors.first(where: { $0.is(CodeBlockItemSyntax.self) }),
              let statements = item.parent else {
            return lookUp(name, from: node)
        }
        let before = Self.count(of: all, before: item.position)
        guard before == Self.count(of: all, before: node.position) else { return lookUp(name, from: node) }
        let place = Place(name: name.name, statements: statements.id, declarationsBefore: before)
        if let found = known[place] { return found }
        let found = lookUp(name, from: node)
        known[place] = .some(found)
        return found
    }

    private func lookUp(_ name: Identifier, from node: Syntax) -> Syntax? {
        lookupCount += 1
        guard !hasGivenUp else { return nil }
        let found = node.localDeclaration(of: name)
        let inClause = conditional[name.name]?.last { $0.isSeen(from: node) }?.declaration
        // Of those that can be seen from one place, the last is the innermost.
        guard let inClause, let found, inClause.position < found.position else { return inClause ?? found }
        return found
    }

    /// How many of `declarations`, which are in the order of the source, start before `position`.
    private static func count(of declarations: [Syntax], before position: AbsolutePosition) -> Int {
        var range = 0..<declarations.count
        while !range.isEmpty {
            let middle = (range.lowerBound + range.upperBound) / 2
            range = declarations[middle].position < position ? middle + 1..<range.upperBound : range.lowerBound..<middle
        }
        return range.lowerBound
    }

    private func add(_ name: TokenSyntax, _ declaration: some SyntaxProtocol) {
        if let key = name.identifier?.name { declarations[key, default: []].append(Syntax(declaration)) }
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for variable in ConditionalVariable.declared(by: node) {
            conditional[variable.name, default: []].append(variable)
        }
        return .visitChildren
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        add(node.identifier, node)
        return .visitChildren
    }

    override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
        add(node.secondName ?? node.firstName, node)
        return .visitChildren
    }

    /// The name that a setter or observer gives to the value.
    override func visit(_ node: AccessorParametersSyntax) -> SyntaxVisitorContinueKind {
        add(node.name, node)
        return .visitChildren
    }

    /// One without such a name has a `newValue` or `oldValue` that isn't written.
    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        guard node.parameters == nil else { return .visitChildren }
        switch node.accessorSpecifier.tokenKind {
        case .keyword(.set), .keyword(.willSet): declarations["newValue", default: []].append(Syntax(node))
        case .keyword(.didSet): declarations["oldValue", default: []].append(Syntax(node))
        default: break
        }
        return .visitChildren
    }

    override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
        add(node.secondName ?? node.firstName, node)
        return .visitChildren
    }

    override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
        add(node.name, node)
        return .visitChildren
    }

    override func visit(_ node: ClosureCaptureSyntax) -> SyntaxVisitorContinueKind {
        add(node.name, node)
        return .visitChildren
    }

    override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        // `catch { … }` has an `error` that isn't written.
        if node.catchItems.isEmpty { declarations["error", default: []].append(Syntax(node)) }
        return .visitChildren
    }
}

extension SyntaxProtocol {
    /// What declares `name` where this is, by Swift's own lookup. Nil if a member is meant.
    func localDeclaration(of name: Identifier) -> Syntax? {
        for result in lookup(name) {
            switch result {
            case .lookForMembers: return nil

            // The nearest comes first.
            case .fromScope(_, let names):
                if let first = names.first { return Syntax(fromProtocol: first.syntax) }

            default: continue
            }
        }
        return nil
    }

    /// Whether this is a parameter of a function, initializer or closure.
    var isParameter: Bool {
        `is`(FunctionParameterSyntax.self) || `is`(ClosureParameterSyntax.self)
            || `is`(ClosureShorthandParameterSyntax.self)
    }
}

private extension SyntaxProtocol {
    /// Whether `node` is in the code that has this parameter.
    func isDeclared(at node: Syntax) -> Bool {
        let code = sequence(first: Syntax(self), next: \.parent).lazy.compactMap { ancestor -> Syntax? in
            if let closure = ancestor.as(ClosureExprSyntax.self) { return Syntax(closure.statements) }
            if let function = ancestor.as(FunctionDeclSyntax.self) { return function.body.map { Syntax($0) } }
            if let method = ancestor.as(SubscriptDeclSyntax.self) { return method.accessorBlock.map { Syntax($0) } }
            return ancestor.as(InitializerDeclSyntax.self)?.body.map { Syntax($0) }
        }.first
        return code.map { $0.position <= node.position && node.position < $0.endPosition } == true
    }
}
