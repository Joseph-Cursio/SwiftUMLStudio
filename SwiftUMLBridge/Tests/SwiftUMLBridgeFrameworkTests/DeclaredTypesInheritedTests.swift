@testable import SwiftUMLBridgeFramework
import Testing

/// What a name means in a class whose superclass or protocol has it too (#312).
@Suite("Declared types, inherited")
struct DeclaredTypesInheritedTests {
    /// The machines in `source`, each as `Host.Enum: first case, …`.
    private func machines(_ source: String) -> [String] {
        StateMachineExtractor.extract(from: source).map { machine in
            "\(machine.identifier): \(machine.states.map(\.name).joined(separator: ", "))"
        }
    }

    private static let machine = "var state: State = .one; func run() { state = .two }"

    private static let outsideSources: [String] = [
        "class Base<State> {}; final class Job: Base<Int> { \(machine) }",
        "class Base<State> {}; final class Job: Base<State> { \(machine) }",
        "class Base<State> {}; class Outer: Base<Int> { struct Job { \(machine) } }",
        "class Base<Value> { typealias State = Value }; final class Job: Base<State> { \(machine) }",
        "class Base { private enum State { case zero } }; final class Job: Base { \(machine) }",
        "class Base { private enum State { case zero(Int) } }; final class Job: Base { \(machine) }",
        "class Base { private struct State {} }; final class Job: Base { \(machine) }",
        "class Base { private typealias State = Int }; final class Job: Base { \(machine) }",
        "class Job { \(machine); func wrap<State>(_ value: State) {} }",
        "extension State.Other {}; final class Job { \(machine) }",
        "protocol Job: AnyObject { associatedtype State; var state: State { get set } }\n"
            + "extension Job where State == Main.State { func run() { state = .two } }",
    ]

    /// In each, the enum at the top of the file is what the name means.
    @Test("what a superclass doesn't give its subclasses isn't what a name in one means", arguments: outsideSources)
    func outside(source: String) {
        #expect(machines("enum State { case one, two }\n\(source)") == ["Job.State: one, two"])
    }
}
