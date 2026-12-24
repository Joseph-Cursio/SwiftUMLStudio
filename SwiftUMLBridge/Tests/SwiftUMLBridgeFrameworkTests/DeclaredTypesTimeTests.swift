@testable import SwiftUMLBridgeFramework
import Testing

/// How long it takes to find which type a name means in a file with many (#312).
@Suite("Declared types, in time")
struct DeclaredTypesTimeTests {
    private static let machine = "static var state: State = .one; static func run() { state = .two }"

    @Test("types nested in extensions, in either order, take a time in proportion to them", arguments: [false, true])
    func nestedExtensions(isReversed: Bool) {
        let names = (0..<100).map { count in (0...count).map { "Type\($0)" }.joined(separator: ".") }
        let unknown = names.map { "extension Else\($0) { \(Self.machine) }" }
        let known = names.indices.dropLast().map { "extension \(names[$0]) { struct Type\($0 + 1) {} }" }
        let extensions = isReversed ? (unknown + known).reversed() : unknown + known
        let source = "enum State { case one, two }; struct Type0 {}\n" + extensions.joined(separator: "\n")
        let start = ContinuousClock.now
        #expect(StateMachineExtractor.extract(from: source).count == 100)
        WallClockLimit.expect(ContinuousClock.now - start, under: .seconds(30))
    }

    @Test("many types and extensions take a time in proportion to them")
    func manyTypes() {
        let types = (0..<2_000).map { "class Type\($0): Type\($0 + 1) { enum State\($0) { case one, two } }" }
        let extensions = (0..<2_000).map { "extension Type\($0) { func run() {} }; extension Elsewhere\($0) {}" }
        let source = (types + extensions).joined(separator: "\n") + "\nfinal class Job { \(Self.machine) }"
        let start = ContinuousClock.now
        #expect(StateMachineExtractor.extract(from: source).isEmpty)
        WallClockLimit.expect(ContinuousClock.now - start, under: .seconds(30))
    }
}
