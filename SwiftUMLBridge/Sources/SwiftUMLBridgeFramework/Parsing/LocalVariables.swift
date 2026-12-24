import SwiftLexicalLookup
import SwiftSyntax

/// The local variables of one member of a type, such as a function, that have the name of a property
/// and nothing to do with it (#311): in `var phase = Phase.idle; phase = .running; print(phase)`, no
/// property changes.
///
/// Code often works a state out in a local variable and hands it on to the property, in too many ways
/// to follow. So a variable counts as unrelated only if its name is used in no other way than those
/// `isHarmless(_:)` knows. In doubt, it is read as the property.
final class LocalVariables {
    /// A place where a name means the same as anywhere else in the same statements, after as many
    /// declarations of it.
    private struct Place: Hashable {
        let name: String
        let statements: SyntaxIdentifier
        let declarationsBefore: Int
    }

    static let prints: Set = ["print", "debugPrint"]

    private let names: LocalNames
    /// The names of Swift's own functions for printing that the file gives to something else.
    private let redeclaredPrints: Set<String>
    private var harmlessNames: [String: Bool] = [:]
    private var variables: [Place: Bool] = [:]
    /// Whether there are so many places to look names up from that it would take too long, as the time for
    /// each grows with the member. Then all of it is left as it is.
    private lazy var isTooLong: Bool = {
        let assigned = names.variables.keys.flatMap { names.references[$0, default: []].filter(\.isAssigned) }
        let places = assigned.map { $0.statementsAround?.id ?? $0.id }
        return Set(places).count > 200
    }()

    init(in member: Syntax, redeclaredPrints: Set<String>) {
        names = LocalNames(in: member)
        self.redeclaredPrints = redeclaredPrints
    }

    /// Whether `target`, which is assigned to, is a variable that has nothing to do with the property
    /// with its name.
    func isUnrelated(_ target: DeclReferenceExprSyntax) -> Bool {
        guard let name = target.baseName.identifier, names.variables[name.name] != nil,
              !names.untraceable.contains(name.name), !isTooLong else { return false }
        // This goes by name alone, not by which of several variables is meant.
        let isHarmless = harmlessNames[name.name] ?? names.references[name.name, default: []].allSatisfy(isHarmless)
        harmlessNames[name.name] = isHarmless
        return isHarmless && isVariable(name, seenFrom: target)
    }

    // MARK: - Lookup

    /// Whether `name` means a local variable where `node` is, and not a member or a parameter.
    private func isVariable(_ name: Identifier, seenFrom node: DeclReferenceExprSyntax) -> Bool {
        guard let statements = node.statementsAround else { return lookUp(name, from: node) }
        // Each lookup goes over the statements around, so many assignments in one list of them would
        // take a time that grows with the square of its length.
        let before = names.variables[name.name]?.count { $0 < node.position } ?? 0
        let place = Place(name: name.name, statements: statements.id, declarationsBefore: before)
        let found = variables[place] ?? lookUp(name, from: node)
        variables[place] = found
        return found
    }

    private func lookUp(_ name: Identifier, from node: DeclReferenceExprSyntax) -> Bool {
        for result in node.lookup(name) {
            switch result {
            case .lookForMembers: return false

            // The nearest comes first.
            case .fromScope(_, let names): return names.first?.syntax.is(IdentifierPatternSyntax.self) == true

            default: continue
            }
        }
        return false
    }

    // MARK: - Uses

    /// Whether the value of `reference` plainly goes no further: it is assigned to, printed or put in a
    /// text. One that is compared or switched over may choose the state that the code goes on to set.
    private func isHarmless(_ reference: DeclReferenceExprSyntax) -> Bool {
        if reference.isAssigned { return true }
        var value = Syntax(reference)
        while let parent = value.parent, parent.is(MemberAccessExprSyntax.self)
                || parent.is(OptionalChainingExprSyntax.self) || parent.is(LabeledExprSyntax.self) {
            // `phase.title` only reads a member. In `phase.apply(to: self)`, the next parent is the call.
            value = parent
        }
        guard let user = value.parent?.as(LabeledExprListSyntax.self)?.parent else { return false }
        // `"\(phase)"` is a text.
        return user.is(ExpressionSegmentSyntax.self) || user.as(FunctionCallExprSyntax.self).map(isPrint) == true
    }

    /// Whether `call` prints its arguments and does nothing else.
    private func isPrint(_ call: FunctionCallExprSyntax) -> Bool {
        guard let name = call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.identifier?.name else {
            return false
        }
        // `print(phase, to: &text)` hands it on.
        return Self.prints.contains(name) && !redeclaredPrints.contains(name) && call.trailingClosure == nil
            && call.arguments.allSatisfy { ["separator", "terminator", nil].contains($0.label?.text) }
    }
}

private extension DeclReferenceExprSyntax {
    /// The assignment to this, if this is what it assigns to.
    var assignment: SequenceExprSyntax? {
        guard let sequence = parent?.parent?.as(SequenceExprSyntax.self) else { return nil }
        let start = Array(sequence.elements.prefix(2))
        return start.count == 2 && start[0].id == id && start[1].is(AssignmentExprSyntax.self) ? sequence : nil
    }

    var isAssigned: Bool { assignment != nil }

    /// The statements that the assignment to this is directly in.
    var statementsAround: CodeBlockItemListSyntax? {
        assignment?.parent?.as(CodeBlockItemSyntax.self)?.parent?.as(CodeBlockItemListSyntax.self)
    }
}
