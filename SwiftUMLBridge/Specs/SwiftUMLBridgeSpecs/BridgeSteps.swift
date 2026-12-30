import Gherkin
import SwiftUMLBridgeFramework

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists. A new phrase
/// goes in both.
enum BridgeSteps {
    static func registry() throws -> StepRegistry<BridgeWorld> {
        var registry = StepRegistry<BridgeWorld>()
        try defineSourceSteps(in: &registry)
        try defineCandidateSteps(in: &registry)
        try defineStateAndTransitionSteps(in: &registry)
        try defineClassDiagramSteps(in: &registry)
        try defineSequenceSteps(in: &registry)
        try defineActivitySteps(in: &registry)
        try defineEntitySteps(in: &registry)
        try defineDependencySteps(in: &registry)
        try defineComponentSteps(in: &registry)
        try defineFileSteps(in: &registry)
        return registry
    }

    // MARK: - Swift source

    private static func defineSourceSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the Swift source:") { world, context in
            try world.write(context.docString().content)
        }
        try registry.define("the Swift file {string}:") { world, context in
            try world.write(context.docString().content, to: context.text(at: 0))
        }
        try registry.define("the configuration:") { world, context in
            try world.configure(context.docString().content)
        }
    }

    // MARK: - State machines

    private static func defineCandidateSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the candidates are:") { world, context in
            try check(
                world.candidates(),
                against: context.dataTable(),
                columns: [
                    Column("candidate") { $0.identifier },
                    Column("confidence") { $0.confidence.rawValue },
                    Column("note", isOptional: true) { $0.notes.joined(separator: " ") },
                ],
                what: "The candidates"
            )
        }
        try registry.define("there are no candidates") { world, context in
            try context.expectNothingBelow()
            let found = try world.candidates().map(\.identifier)
            try expect(found.isEmpty, "The candidates are: \(found.joined(separator: ", ")).")
        }
        try registry.define("the candidate {word} has {word} confidence") { world, context in
            try context.expectNothingBelow()
            let candidate = try world.nameCandidate(context.text(at: 0))
            try expectEqual(
                candidate.confidence.rawValue,
                context.text(at: 1),
                what: "The confidence of \(candidate.identifier)"
            )
        }
    }

    private static func defineStateAndTransitionSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("its states are:") { world, context in
            let candidate = try world.candidateNamedLast()
            try check(
                candidate.states,
                against: context.dataTable(),
                columns: [
                    Column("state") { $0.name },
                    Column("initial") { $0.isInitial ? "yes" : "" },
                    Column("final") { $0.isFinal ? "yes" : "" },
                ],
                what: "The states of \(candidate.identifier)"
            )
        }
        try registry.define("its transitions are:") { world, context in
            let candidate = try world.candidateNamedLast()
            let table = try context.dataTable()
            // A guard the table has no column for would be left out of the documentation unnoticed.
            let hasGuard = candidate.transitions.contains { $0.guardText != nil }
            try check(
                candidate.transitions,
                against: table,
                columns: [
                    Column("from") { $0.from },
                    Column("to") { $0.toState },
                    Column("trigger") { $0.trigger ?? "" },
                    Column("guard", isOptional: !hasGuard) { $0.guardText ?? "" },
                ],
                what: "The transitions of \(candidate.identifier)"
            )
        }
    }

    // MARK: - Class diagrams

    /// The formats a scenario can name, as it names them.
    static let textFormats: [(name: String, format: DiagramFormat)] = [
        ("PlantUML", .plantuml),
        ("Mermaid", .mermaid),
    ]

    private static func defineClassDiagramSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the class diagram's relationships are:") { world, context in
            let expected = try context.docString().content
            for (name, format) in textFormats {
                try check(world.classDiagram(in: format), named: name, has: expected)
            }
        }
        // A phrase for each, not a {word}: a misspelled format is then a step no definition matches,
        // which fails a @wip scenario as well.
        for (name, format) in textFormats {
            try registry.define("the \(name) class diagram's relationships are:") { world, context in
                try check(world.classDiagram(in: format), named: name, has: context.docString().content)
            }
        }
        try registry.define("the class diagram's boxes are:") { world, context in
            let (plantUML, mermaid) = try (world.classDiagram(in: .plantuml), world.classDiagram(in: .mermaid))
            try check(
                ClassBoxesText(plantUML: plantUML.text, mermaid: mermaid.text).rows(),
                against: context.dataTable(),
                columns: [
                    Column("type") { $0.type },
                    Column("kind") { $0.kind },
                    Column("member") { $0.member },
                ],
                what: "The boxes"
            )
        }
        try registry.define("the class diagram mentions {string}") { world, context in
            try context.expectNothingBelow()
            for (name, format) in textFormats {
                let words = try context.text(at: 0)
                let text = try world.classDiagram(in: format).text
                try expect(text.contains(words), "\(name) has no \"\(words)\".")
            }
        }
        try registry.define("the class diagram has no relationships") { world, context in
            try context.expectNothingBelow()
            for (name, format) in textFormats {
                try check(world.classDiagram(in: format), named: name, has: "")
            }
        }
    }

    /// Checks that `diagram` writes exactly the relationships `expected` lists, a line each, in order.
    private static func check(_ diagram: ClassDiagramText, named format: String, has expected: String) throws {
        try expectEqual(
            rows: diagram.relationships.map { [$0] },
            expected.split(whereSeparator: \.isNewline).map { [String($0)] },
            what: "The relationships in \(format)"
        )
    }

    // MARK: - Tables

    /// A column a table can have, and what goes in it for each row.
    struct Column<Row> {
        let name: String
        let isOptional: Bool
        let value: (Row) -> String

        init(_ name: String, isOptional: Bool = false, value: @escaping (Row) -> String) {
            self.name = name
            self.isOptional = isOptional
            self.value = value
        }
    }

    /// Checks that `table` has a row for each of `rows`, in order, under a header that names
    /// `columns` in order. It may leave out only an optional column.
    static func check<Row>(
        _ rows: [Row],
        against table: DataTable,
        columns: [Column<Row>],
        what: String
    ) throws {
        let header = table.header ?? []
        let used = columns.filter { !$0.isOptional || header.contains($0.name) }
        try expectEqual(header, used.map(\.name), what: "The columns of the table")
        let actual = rows.map { row in used.map { $0.value(row) } }
        try expectEqual(rows: actual, Array(table.rows.dropFirst()), what: what, header: header)
    }
}

extension StepContext {
    /// Fails a step with a table or doc string that it wouldn't read, and so wouldn't check.
    func expectNothingBelow() throws {
        try expect(
            step.docString == nil && step.dataTable == nil,
            "\"\(step.text)\" doesn't read the table or text under it."
        )
    }

    /// The value of the `{string}` or `{word}` parameter at `index`.
    func text(at index: Int) throws -> String {
        switch arguments[index] {
        case let .string(text), let .word(text): return text
        default: throw StepFailure("Parameter \(index + 1) of \"\(step.text)\" isn't text.")
        }
    }

    /// The value of the `{int}` parameter at `index`.
    func number(at index: Int) throws -> Int {
        guard case let .int(number) = arguments[index] else {
            throw StepFailure("Parameter \(index + 1) of \"\(step.text)\" isn't a number.")
        }
        return number
    }
}
