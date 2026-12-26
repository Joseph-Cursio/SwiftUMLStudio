import Gherkin
import SwiftUMLBridgeFramework

extension BridgeSteps {
    /// The steps on sequence diagrams.
    static func defineSequenceSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the calls from {word} are:") { world, context in
            try checkCalls(world.sequenceDiagrams(from: context.text(at: 0)), against: context.dataTable())
        }
        try registry.define("the calls from {word} at depth {int} are:") { world, context in
            let diagrams = try world.sequenceDiagrams(from: context.text(at: 0), depth: context.number(at: 1))
            try checkCalls(diagrams, against: context.dataTable())
        }
        try registry.define("{word} makes no calls") { world, context in
            try context.expectNothingBelow()
            try checkCalls(world.sequenceDiagrams(from: context.text(at: 0)), against: DataTable(rows: [callColumns]))
        }
        try registry.define("{word} is not an entry point") { world, context in
            try context.expectNothingBelow()
            let entry = try context.text(at: 0)
            let isFound = try world.findsEntry(entry)
            try expect(!isFound, "\(entry) is an entry point.")
        }
        try registry.define("the entry points are:") { world, context in
            try check(
                world.entryPoints(),
                against: context.dataTable(),
                columns: [Column("entry point") { $0 }],
                what: "The entry points"
            )
        }
        for (name, format) in textFormats {
            try registry.define("the \(name) sequence diagram from {word} is:") { world, context in
                try check(
                    world.sequenceDiagram(from: context.text(at: 0), in: format).text,
                    is: context.docString().content,
                    what: "The \(name) sequence diagram"
                )
            }
        }
    }

    private static let callColumns = ["from", "to", "call"]

    /// Checks that the diagram in each format, by the format's name, draws exactly the calls in
    /// `table`, in order.
    static func checkCalls(_ diagrams: [(format: String, text: String)], against table: DataTable) throws {
        for (format, text) in diagrams {
            let calls = SequenceDiagramText(text: text).calls
            // An asynchronous call the table has no column for would be left out unnoticed.
            let hasAsync = calls.contains(where: \.isAsync)
            try check(
                calls,
                against: table,
                columns: [
                    Column("from") { $0.from },
                    Column("to") { $0.target ?? "?" },
                    Column("call") { $0.call },
                    Column("async", isOptional: !hasAsync) { $0.isAsync ? "yes" : "" },
                ],
                what: "The calls in \(format)"
            )
        }
    }

    /// Checks that `text` is `expected`, line by line.
    static func check(_ text: String, is expected: String, what: String) throws {
        func rows(_ text: String) -> [[String]] {
            text.split(separator: "\n", omittingEmptySubsequences: false).map { [String($0)] }
        }
        try expectEqual(rows: rows(text), rows(expected), what: what)
    }
}
