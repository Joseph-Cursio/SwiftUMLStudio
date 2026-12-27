import Foundation
import SwiftSyntax

/// Walks a parsed Swift source file and extracts static call edges from function bodies.
///
/// Resolved callee types:
/// - `self.method()` and `Self.method()` → same type as caller
/// - `TypeName.method()` (uppercase receiver) and `TypeName().method()` → treat as type name
/// - `bareMethod()` → same type as caller
///
/// Unresolved:
/// - `variable.method()` (lowercase receiver) → `isUnresolved = true`, `calleeType = nil`
/// - `TypeName.make().method()`, `TypeName.all[0].method()`, closures or other complex
///   expressions → `isUnresolved = true`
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
    /// The file being read, which with a position tells one declaration from every other.
    private var file: URL?
    /// The name of a type with the typealias that it starts with read
    /// (`TypeAliasResolver.spelledOut`). The name itself by default.
    private var spellOut: (String) -> String = \.self
    /// The type's name as the last call to a type by its name has it, before typealiases are followed.
    private var writtenCallee = ""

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
                parameters: node.signature.parameterClause.parameters.map {
                    CallParameter(
                        label: $0.firstName.canonicalName, hasDefault: $0.defaultValue != nil,
                        isVariadic: $0.ellipsis != nil
                    )
                },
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

        let isAsync = awaitedCalls.contains(node.id)
        var edge = resolveCallee(node: node, callerType: callerType, callerMethod: callerMethod, isAsync: isAsync)
        edge.callerBody = bodyStack.last
        edge.callerPath = typeStack.joined(separator: ".")
        edge.isAsyncIfDeclared = !onlyAwaitedCalls.contains(node.id) && isCovered(node)
        if node.trailingClosure == nil, node.additionalTrailingClosures.isEmpty {
            edge.argumentLabels = node.arguments.map { $0.label?.canonicalName ?? "_" }
        }
        if !edge.isUnresolved {
            edge.isToSelf = edge.calleeType == callerType && isSelfCall(node.calledExpression)
            edge.isImplicitMember = node.firstToken(viewMode: .sourceAccurate)?.tokenKind == .period
            edge.calleePaths = calleePaths(of: edge)
            locateCallee(of: &edge, at: node)
        }
        edges.append(edge)
        return .visitChildren
    }

    /// The whole names the type that `edge` calls can have. A name is looked up in each type written
    /// around the call, innermost first. `extension Shop.Order` is one type there, so `Shop`'s other
    /// types aren't seen in it by their last name alone (#337).
    private func calleePaths(of edge: CallEdge) -> [String] {
        guard !edge.isToSelf else { return [spellOut(typeStack.joined(separator: "."))] }
        guard let name = edge.calleeType else { return [] }
        let around = typeStack.indices.reversed().map { typeStack[...$0].joined(separator: ".") }
        // What a typealias stands for isn't looked up from here again.
        return around.map { "\(spellOut($0)).\(writtenCallee)" } + [name, spellOut(name)]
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

    /// Whether `called` calls into the type around it: a bare name, `.name`, `self.name`,
    /// `self().name`, or the same with `Self`.
    private func isSelfCall(_ called: ExprSyntax) -> Bool {
        if called.is(DeclReferenceExprSyntax.self) { return true }
        guard let member = called.as(MemberAccessExprSyntax.self) else { return false }
        guard let base = member.base else { return true }
        return (base.instantiatedType ?? base).isSelf
    }

    // MARK: - Resolution

    private func resolveCallee(
        node: FunctionCallExprSyntax,
        callerType: String,
        callerMethod: String,
        isAsync: Bool
    ) -> CallEdge {
        let calledExpr = node.calledExpression

        if let memberAccess = calledExpr.as(MemberAccessExprSyntax.self) {
            return resolveMemberAccess(
                memberAccess, callerType: callerType,
                callerMethod: callerMethod, isAsync: isAsync
            )
        }
        if let declRef = calledExpr.as(DeclReferenceExprSyntax.self) {
            let methodName = declRef.baseName.canonicalName
            return CallEdge(
                callerType: callerType, callerMethod: callerMethod,
                calleeType: callerType, calleeMethod: methodName,
                isAsync: isAsync, isUnresolved: false
            )
        }
        // Closure or other complex expression — unresolved
        let rawDesc = calledExpr.singleLineDescription
        return CallEdge(
            callerType: callerType, callerMethod: callerMethod,
            calleeType: nil, calleeMethod: rawDesc,
            isAsync: isAsync, isUnresolved: true
        )
    }

    private func resolveMemberAccess(
        _ memberAccess: MemberAccessExprSyntax,
        callerType: String,
        callerMethod: String,
        isAsync: Bool
    ) -> CallEdge {
        let methodName = memberAccess.declName.baseName.canonicalName
        guard let base = memberAccess.base else {
            return CallEdge(
                callerType: callerType, callerMethod: callerMethod,
                calleeType: callerType, calleeMethod: methodName,
                isAsync: isAsync, isUnresolved: false
            )
        }
        let calleeType = receiverType(of: base, callerType: callerType)
        return CallEdge(
            callerType: callerType, callerMethod: callerMethod,
            calleeType: calleeType, calleeMethod: methodName,
            isAsync: isAsync, isUnresolved: calleeType == nil
        )
    }

    /// The type a call to a member of `base` goes to, or `nil` when `base` is a value whose type
    /// cannot be told.
    private func receiverType(of base: ExprSyntax, callerType: String) -> String? {
        let receiver = base.instantiatedType ?? base
        // `self.refresh()`, or `self().refresh()` through `callAsFunction`. `Self` is the type
        // around the call as well (#336).
        if receiver.isSelf { return callerType }
        // A type written as the receiver, or as what makes it, is named as an extension of it is
        // listed: `Foo<Int>.make()`, `Outer<Int>.Inner.make()`, `[Int].make()` and `Foo<Int>().run()`
        // call into `Foo`, `Outer.Inner`, `Array` and `Foo` (#66). Each name in it reads as Swift
        // reads it, so `` `Plain`.make() `` calls into `Plain` (#123).
        //
        // `Store.shared` is read as a type too. What a call or a subscript gives, as in
        // `Store.make()` and `Store.all[0]`, is a value, though its text starts the same way (#336).
        guard let name = receiver.typeReferenceName ?? base.pathFromSelf
                ?? (base.isMemberPath ? base.singleLineDescription : nil),
              name.first?.isUppercase == true else { return nil }
        // `Alias.make()` calls into the aliased type (#125).
        let written = name.hasPrefix("Self.") ? callerType + name.dropFirst("Self".count) : name
        writtenCallee = written
        return resolveTypeName(written)
    }

    // MARK: - Static factory

    /// Result of an extraction run
    internal struct ExtractionResult: Sendable {
        let edges: [CallEdge]
        let methods: [String]
        /// Every function with a body in a type, in the order it is written, which calls are
        /// filed under.
        let bodies: [CallBody]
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
            return ExtractionResult(
                edges: extractor.edges, methods: Array(extractor.methods).sorted(), bodies: extractor.bodies
            )
        }
    }

    /// The one body an entry typed as `name.method`, where `name` can come to any of `types`
    /// (`TypeAliasResolver.entryTypes(of:)`), is drawn from, and `nil` when none is. Sequence and
    /// activity diagrams both start from it, so they draw the same code (#235). A body counts
    /// however little it does: a `run` with no calls is still that type's. Only a member that can
    /// be named from outside a body counts, so not a function local to a body, nor a member of a
    /// type local to one. Each of `types` in turn: a top-level type's body or an extension filed
    /// under that spelling, so `extension OB.IB` is `OB.IB` whichever file is read first, then a
    /// nested type whose whole spelling it is, so `OB.IB.run` is the `run` of an `IB` declared
    /// inside `OB`. Failing every type, a nested type of the innermost name `name` was typed as,
    /// which is how the entry list offers it: `IB` from a typealias is the top-level `IB`, not
    /// `OC.IB` (#234). Where several bodies are met, as overloads, or as same-named nested types,
    /// the first is drawn, in the order the files were read and the code is written in each.
    static func entryBody(
        named name: String, among types: [String], method: String, in bodies: [CallBody]
    ) -> CallBody? {
        let named = bodies.filter { $0.isNameable && $0.method == method }
        for type in types {
            if let body = named.first(where: { $0.depth == 1 && $0.path == type }) { return body }
            if let body = named.first(where: { $0.depth > 1 && $0.path == type }) { return body }
        }
        return named.first { $0.depth > 1 && ($0.type == name || $0.path == name) }
    }

    /// Collect every `Type.method` entry point defined across the given source paths.
    static func entryPoints(for paths: [String]) -> [String] {
        let sources = readSources(for: paths)
        let aliases = TypeAliasResolver(sources: sources)
        var allMethods = Set<String>()
        for source in sources {
            allMethods.formUnion(extract(from: source.contents, file: source.file, aliases: aliases).methods)
        }
        return allMethods.sorted()
    }

    /// Every readable Swift file under `paths`, in `FileCollector` order, with its contents.
    static func readSources(for paths: [String]) -> [(file: URL, contents: String)] {
        FileCollector().getFiles(for: paths).compactMap { file in
            (try? String(contentsOf: file, encoding: .utf8)).map { (file, $0) }
        }
    }

    /// An entry point as it was typed in, such as the halves of the CLI's `--entry`, named as
    /// `entryPoints(for:)` lists it: each name, and each component of a dotted type, as Swift
    /// reads it. So `` `Plain`.helper `` is `Plain.helper`, which it calls (#123), and
    /// `Keyed.default` is `` Keyed.`default` ``, as a call written `self.default()` names it (#130).
    static func listedEntryPoint(type: String, method: String) -> (type: String, method: String) {
        (type.canonicalDottedName, method.canonicalMemberIdentifier)
    }
}

private extension ExprSyntax {
    /// Whether this is `self` or `Self`. Told from the token, so a comment beside it does not count
    /// and `` `self` `` is `self` as well, though `canonicalName` keeps its backticks.
    var isSelf: Bool {
        let name = self.as(DeclReferenceExprSyntax.self)?.baseName.expressionName
        return name == "self" || name == "Self"
    }

    /// What `Foo()`, `Foo.init()` and `self()` make a value from: `Foo` and `self`. `nil` for a
    /// call of any other member, whose result can be of any type.
    var instantiatedType: ExprSyntax? {
        guard let called = self.as(FunctionCallExprSyntax.self)?.calledExpression else { return nil }
        if let member = called.as(MemberAccessExprSyntax.self), member.namesInitializer { return member.base }
        return called.isSelf || called.typeReferenceName != nil ? called : nil
    }

    /// `Self.shared` for a path of names from `Self`, without the spaces and comments in it.
    var pathFromSelf: String? {
        if let reference = self.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.expressionName == "Self" ? "Self" : nil
        }
        guard let member = self.as(MemberAccessExprSyntax.self),
              let path = member.base?.pathFromSelf else { return nil }
        return path + "." + member.declName.baseName.canonicalName
    }

    /// Whether this is only names with dots between them, as `Store.shared` and `Box<Int>.shared` are.
    var isMemberPath: Bool {
        switch self.as(ExprSyntaxEnum.self) {
        case .declReferenceExpr: true
        case .genericSpecializationExpr(let specialized): specialized.expression.isMemberPath
        case .memberAccessExpr(let member): member.base?.isMemberPath == true
        default: false
        }
    }
}
