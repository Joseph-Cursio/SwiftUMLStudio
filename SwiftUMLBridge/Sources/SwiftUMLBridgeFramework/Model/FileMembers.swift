import Foundation

/// A function outside any type, or a closure in a variable there.
struct OutsideFunction: Sendable {
    /// Nil for a closure, whose parameters aren't read.
    let parameters: [CallParameter]?
    /// The only file that can call it, if it is private.
    let onlyFile: URL?

    func canBeCalled(by edge: CallEdge) -> Bool {
        guard onlyFile == nil || onlyFile == edge.file else { return false }
        guard let parameters, let passed = edge.overload?.arguments else { return true }
        return CallParameter.accept(parameters, passed) || CallParameter.acceptClosureAnywhere(parameters, passed)
    }
}

/// What one file declares, for `ProjectMembers`.
struct FileMembers: Sendable {
    let file: URL?
    /// What the code of every file sees.
    var shared = TypeDeclarations()
    /// The private types and typealiases, and those local to a body.
    var own = TypeDeclarations()
    /// The functions outside any type, by name.
    var functions: [String: [OutsideFunction]] = [:]
}
