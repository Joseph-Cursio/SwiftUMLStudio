import SwiftSyntax

/// A local variable that is declared among the statements of an `#if`, as in
/// `#if DEBUG` / `let phase = …` / `#endif`. Swift's own lookup doesn't find those.
struct ConditionalVariable {
    /// The pattern with its name.
    let declaration: Syntax
    let name: String
    private let end: AbsolutePosition
    /// The clauses that it is in, from the innermost out.
    private let clauses: [IfConfigClauseSyntax]
    /// The statements that have the outermost `#if`.
    private let scope: Syntax

    /// The variables that `node` declares, if it is directly in a clause of an `#if`.
    static func declared(by node: VariableDeclSyntax) -> [Self] {
        var around: [IfConfigClauseSyntax] = []
        var statements = node.parent?.as(CodeBlockItemSyntax.self)?.parent
        while let clause = statements?.parent?.as(IfConfigClauseSyntax.self) {
            around.append(clause)
            // Past the list of clauses, the `#if` and its place among the statements around.
            let ifConfig = clause.parent?.parent?.as(IfConfigDeclSyntax.self)
            statements = ifConfig?.parent?.as(CodeBlockItemSyntax.self)?.parent
        }
        guard let statements, !around.isEmpty else { return [] }
        return node.bindings.flatMap { names(in: $0.pattern) }.compactMap { pattern in
            guard let identifier = pattern.identifier.identifier else { return nil }
            return Self(
                declaration: Syntax(pattern), name: identifier.name, end: node.endPosition,
                clauses: around, scope: statements
            )
        }
    }

    private static func names(in pattern: PatternSyntax) -> [IdentifierPatternSyntax] {
        if let single = pattern.as(IdentifierPatternSyntax.self) { return [single] }
        return pattern.as(TuplePatternSyntax.self)?.elements.flatMap { names(in: $0.pattern) } ?? []
    }

    /// Whether its name can mean it at `node`. It can after the `#endif`, but not in another clause.
    func isSeen(from node: Syntax) -> Bool {
        end <= node.position && node.position < scope.endPosition && clauses.allSatisfy { clause in
            node.position < clause.endPosition || clause.parent.map { $0.endPosition <= node.position } == true
        }
    }
}
