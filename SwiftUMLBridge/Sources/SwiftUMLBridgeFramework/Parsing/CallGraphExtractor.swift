import Foundation
import SwiftSyntax

/// Walks a parsed Swift source file and extracts static call edges from function bodies.
///
/// Which type a call goes to is told in two steps (#336): `callee(of:)` goes by the call and the code around
/// it, and `ProjectMembers.resolved(_:)` by what all of the sources declare.
///
/// Not calls: an enum case in a pattern, and the condition of an `#if`.
///
/// A call is asynchronous if an `await` or an `async let` is applied to it (`ExprSyntax.awaitedCalls`),
/// and where that is a guess, `CallGraph` goes by how the method is declared.
final class CallGraphExtractor: TypeStackVisitor {
    private var edges: [CallEdge] = []
    private var methods: Set<String> = []
    private var bodies: [CallBody] = []
    private var methodStack: [String] = []
    /// The `CallBody.identifier` of each function `methodStack` names.
    private var bodyStack: [String] = []
    /// The enum cases in the patterns read so far, which are written like calls.
    private var casePatterns: Set<SyntaxIdentifier> = []
    /// The calls read so far that an `await` or an `async let` is applied to, and those of them that
    /// it can only be for.
    private var awaitedCalls: Set<SyntaxIdentifier> = []
    private var onlyAwaitedCalls: Set<SyntaxIdentifier> = []
    /// The expressions read so far in which an `await` or an `async let` covers every call.
    private var awaitedExpressions: Set<SyntaxIdentifier> = []
    /// The closures in what the call being read is made on and passes, `nil` outside of one.
    private var passedClosures: [ClosureExprSyntax]?
    /// The `defer`s read so far in each of the blocks of code around, innermost last.
    private var deferred: [[DeferStmtSyntax]] = []
    /// The file being read, which with a position tells one declaration from every other.
    private var file: URL?
    /// What the bare names in the file mean.
    let declarations = LocalDeclarations()

    // MARK: - Function declarations (push/pop methodStack)

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let methodName = node.name.canonicalName
        let offset = node.positionAfterSkippingLeadingTrivia.utf8Offset
        if let typeName = typeStack.last, node.body != nil {
            // Only a member, of a type that can be named, can be an entry: a function local to a
            // body is no member, a type local to a body cannot be named from outside it, and a
            // protocol requirement has nothing to draw (#234, #235).
            let isNameable = node.isMember && !node.isInsideBody
            if isNameable { methods.insert("\(typeName).\(methodName)") }
            bodies.append(CallBody(
                file: file, offset: offset, type: typeName, path: typeStack.joined(separator: "."),
                wholePath: spellOut(typeStack.joined(separator: ".")),
                depth: typeStack.count, method: methodName,
                parameters: node.signature.parameterClause.parameters.map { CallParameter($0) },
                isStatic: node.modifiers.isStatic,
                isAsync: node.signature.effectSpecifiers?.asyncSpecifier?.tokenKind == .keyword(.async),
                isNameable: isNameable,
                localType: localTypeIdentifier(around: node)
            ))
        }
        methodStack.append(methodName)
        bodyStack.append(CallBody.identifier(file: file, offset: offset))
        return .visitChildren
    }
    override func visitPost(_: FunctionDeclSyntax) {
        methodStack.removeLast()
        bodyStack.removeLast()
    }

    /// The type local to a body nearest around `node`, when the type nearest around it is one.
    private func localTypeIdentifier(around node: some SyntaxProtocol) -> String? {
        guard let type = node.enclosingTypeDeclaration, type.isInsideBody else { return nil }
        return CallBody.identifier(file: file, offset: type.positionAfterSkippingLeadingTrivia.utf8Offset)
    }

    // MARK: - Not calls

    /// `case .failed(let code)` calls no `failed()` (#336).
    override func visit(_ node: ExpressionPatternSyntax) -> SyntaxVisitorContinueKind {
        casePatterns.formUnion(node.casePatterns.map(\.id))
        return .visitChildren
    }

    /// The condition of an `#if`, as in `os(macOS)`, is a question to the compiler (#336).
    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        if let elements = node.elements { walk(elements) }
        return .skipChildren
    }

    // MARK: - Asynchronous calls

    override func visit(_ node: AwaitExprSyntax) -> SyntaxVisitorContinueKind {
        waitFor(node.expression)
        return .visitChildren
    }

    /// `async let total = sum()` waits for `sum()` where `total` is read (#338).
    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.modifiers.contains(where: { $0.name.tokenKind == .keyword(.async) }) {
            for value in node.bindings.compactMap(\.initializer?.value) {
                awaitedExpressions.insert(value.id)
                value.branchValues.forEach(waitFor)
            }
        }
        return .visitChildren
    }

    /// `await` covers what is to the right of it as well, as `second()` in `await first() + second()`.
    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        awaitedExpressions.formUnion(node.elements.drop { !$0.isAwait }.dropFirst().map(\.id))
        return .visitChildren
    }

    private func waitFor(_ expression: ExprSyntax) {
        awaitedCalls.formUnion(expression.awaitedCalls.map(\.id))
        if let call = expression.onlyCall { onlyAwaitedCalls.insert(call.id) }
        awaitedExpressions.insert(expression.id)
    }

    /// Whether an `await` or an `async let` covers `call`. One outside a closure doesn't cover what
    /// is in it.
    private func isCovered(_ call: FunctionCallExprSyntax) -> Bool {
        var node: Syntax? = Syntax(call)
        while let current = node, !current.is(CodeBlockItemSyntax.self) {
            if awaitedExpressions.contains(current.id) { return true }
            node = current.parent
        }
        return false
    }

    // MARK: - Function calls

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        guard let callerType = typeStack.last, let callerMethod = methodStack.last,
              !casePatterns.contains(node.id) else { return .visitChildren }

        // What a call is made on and passes runs before it, and a closure after (#339).
        let passed = [Syntax(node.calledExpression), Syntax(node.arguments), node.trailingClosure.map(Syntax.init)]
        let closures = closuresPassed(in: passed + [Syntax(node.additionalTrailingClosures)])

        let isAsync = awaitedCalls.contains(node.id)
        let callee = callee(of: node)
        var edge = CallEdge(
            callerType: callerType, callerMethod: callerMethod,
            calleeType: callee.type?.name, calleeMethod: callee.method,
            isAsync: isAsync, isUnresolved: callee.type == nil
        )
        edge.callerBody = bodyStack.last
        edge.callerPath = typeStack.joined(separator: ".")
        edge.isAsyncIfDeclared = !onlyAwaitedCalls.contains(node.id) && isCovered(node)
        edge.overload = CalledOverload(of: node)
        edge.file = file
        edge.typesAround = typesAround
        edge.target = callee.target
        edge.isOnType = callee.isOnType
        edge.isToSelf = callee.type != nil && callee.type == edge.typesAround.first
        edge.calleePaths = callee.type?.paths ?? []
        if !edge.isUnresolved { locateCallee(of: &edge, at: node) }
        edges.append(edge)

        walkCode(of: closures)
        return .skipChildren
    }

    /// A closure passed to a subscript runs there, before the call that its value is for.
    override func visit(_ node: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        walk(node.calledExpression)
        let passed = [Syntax(node.arguments), node.trailingClosure.map(Syntax.init)]
        walkCode(of: closuresPassed(in: passed + [Syntax(node.additionalTrailingClosures)]))
        return .skipChildren
    }

    /// Walks `passed`, but for the code of the closures in it, which it gives.
    private func closuresPassed(in passed: [Syntax?]) -> [ClosureExprSyntax] {
        let outerClosures = passedClosures
        defer { passedClosures = outerClosures }
        passedClosures = []
        for node in passed.compactMap(\.self) { walk(node) }
        return passedClosures ?? []
    }

    private func walkCode(of closures: [ClosureExprSyntax]) {
        let outerClosures = passedClosures
        defer { passedClosures = outerClosures }
        passedClosures = nil
        for closure in closures { walk(closure.statements) }
    }

    /// The code of a closure that a call is passed waits for the call.
    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        guard passedClosures != nil else { return .visitChildren }
        if let signature = node.signature { walk(signature) }
        passedClosures?.append(node)
        return .skipChildren
    }

    /// A `defer` runs at the end of the code around it, the last one first.
    override func visit(_ node: DeferStmtSyntax) -> SyntaxVisitorContinueKind {
        guard !deferred.isEmpty else { return .visitChildren }
        deferred[deferred.count - 1].append(node)
        return .skipChildren
    }

    /// The code under an `#if` is part of the code around it.
    override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.is(IfConfigClauseSyntax.self) != true { deferred.append([]) }
        return .visitChildren
    }

    override func visitPost(_ node: CodeBlockItemListSyntax) {
        guard node.parent?.is(IfConfigClauseSyntax.self) != true else { return }
        for statement in deferred.removeLast().reversed() { walk(statement.body) }
    }

    /// Which body a resolved call reaches, where the name alone cannot say (#235). A bare call
    /// reaches a function local to a body around it before any member. A call to `self` in a
    /// member of a type local to a body reaches that type's members, and so does a call through
    /// the name of a type a body around it declares. Any other reaches a member that can be named.
    private func locateCallee(of edge: inout CallEdge, at node: FunctionCallExprSyntax) {
        let called = node.calledExpression
        if let bare = called.as(DeclReferenceExprSyntax.self) {
            if let local = node.localFunction(named: bare.baseName.canonicalName) {
                edge.calleeBody = CallBody.identifier(
                    file: file, offset: local.positionAfterSkippingLeadingTrivia.utf8Offset
                )
                return
            }
        }
        if edge.isToSelf {
            edge.calleeLocalType = localTypeIdentifier(around: node)
        } else if let calleeType = edge.calleeType, let local = node.localType(named: calleeType) {
            edge.calleeLocalType = CallBody.identifier(
                file: file, offset: local.positionAfterSkippingLeadingTrivia.utf8Offset
            )
        }
    }

    // MARK: - Static factory

    /// Result of an extraction run
    internal struct ExtractionResult: Sendable {
        let edges: [CallEdge]
        let methods: [String]
        /// Every function with a body in a type, in the order it is written, which calls are
        /// filed under.
        let bodies: [CallBody]
        /// The names of the types in the file.
        let typeNames: ProjectTypeNames
        /// What the types in the file have, and the functions outside them.
        let members: FileMembers
    }

    /// Parse `source` and extract all call edges and method definitions. With the project's
    /// `aliases` and the `file` the source was read from, a name written through a typealias is
    /// the aliased type's (#125).
    static func extract(
        from source: String, file: URL? = nil, aliases: TypeAliasResolver = .withoutProject
    ) -> ExtractionResult {
        ParsingStack.run {
            let sourceFile = ParsingStack.parse(source, file: file)
            let extractor = CallGraphExtractor(viewMode: .sourceAccurate)
            extractor.file = file
            let imports = ImportExtractor.importedModules(in: sourceFile)
            extractor.resolveTypeName = { aliases.resolve($0, in: file, imports: imports) }
            extractor.spellOut = { aliases.spelledOut($0, in: file, imports: imports) }
            extractor.walk(sourceFile)
            let members = TypeMembersVisitor(file: file)
            members.resolveTypeName = extractor.resolveTypeName
            members.spellOut = extractor.spellOut
            members.walk(sourceFile)
            return ExtractionResult(
                edges: extractor.edges, methods: Array(extractor.methods).sorted(), bodies: extractor.bodies,
                typeNames: TypeNamesVisitor.typeNames(in: sourceFile), members: members.members
            )
        }
    }
}
