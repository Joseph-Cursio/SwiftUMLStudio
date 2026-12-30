import SwiftSyntax

/// What is told of enums, whose cases can be states.
extension DeclaredTypes {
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

    /// The last enum in the file that is called `name`, of those whose cases can be states.
    func lastEnum(named name: String) -> Path? { enumsByName[name] }
}
