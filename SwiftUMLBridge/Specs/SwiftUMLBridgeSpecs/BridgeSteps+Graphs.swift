import Gherkin
import SwiftUMLBridgeFramework

extension BridgeSteps {
    /// The steps on activity diagrams.
    static func defineActivitySteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the ways through {word} are:") { world, context in
            let ways = try world.activityDiagram(of: context.text(at: 0)).ways()
            // A condition the table has no column for would be left out unnoticed.
            let hasCondition = ways.contains { !$0.condition.isEmpty }
            try check(
                ways,
                against: context.dataTable(),
                columns: [
                    Column("from") { $0.from },
                    Column("to") { $0.next },
                    Column("when", isOptional: !hasCondition) { $0.condition },
                ],
                what: "The ways through the method"
            )
        }
    }

    /// The steps on dependency graphs.
    static func defineDependencySteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the dependencies between types are:") { world, context in
            try checkArrows(in: world, of: .types, against: context.dataTable())
        }
        try registry.define("there are no dependencies between types") { world, context in
            try context.expectNothingBelow()
            try checkArrows(in: world, of: .types, against: DataTable(rows: [["from", "to", "kind"]]))
        }
        try registry.define("the dependencies between modules are:") { world, context in
            try checkArrows(in: world, of: .modules, against: context.dataTable())
        }
        for (name, mode) in [("types", DepsMode.types), ("modules", .modules)] {
            try registry.define("the \(name) on a cycle are {string}") { world, context in
                try checkCycle(in: world, of: mode, is: context.text(at: 0))
            }
            try registry.define("no \(name) are on a cycle") { world, context in
                try context.expectNothingBelow()
                try checkCycle(in: world, of: mode, is: "")
            }
        }
    }

    /// The steps on component diagrams.
    static func defineComponentSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the components are:") { world, context in
            try check(
                world.componentDiagram().components(),
                against: context.dataTable(),
                columns: [
                    Column("component") { $0.name },
                    Column("kind") { $0.kind },
                    Column("provides") { $0.provided.joined(separator: ", ") },
                ],
                what: "The components"
            )
        }
        try registry.define("the dependencies between components are:") { world, context in
            let diagram = try world.componentDiagram()
            for (name, drawing) in [("PlantUML", diagram.plantUML), ("Mermaid", diagram.mermaid)] {
                try expectEqual(
                    rows: [["from", "to"]] + drawing.arrows, context.dataTable().rows, what: "The arrows in \(name)"
                )
            }
        }
    }

    /// Checks both formats' arrows, in order. Mermaid writes no kind.
    private static func checkArrows(in world: BridgeWorld, of mode: DepsMode, against table: DataTable) throws {
        let plantUML = try world.dependencyGraph(of: mode, in: .plantuml).arrows
        try check(
            plantUML,
            against: table,
            columns: [
                Column("from") { $0.from },
                Column("to") { $0.target },
                Column("kind", isOptional: mode == .modules) { $0.kind },
            ],
            what: "The dependencies in PlantUML"
        )
        try expectEqual(
            rows: world.dependencyGraph(of: mode, in: .mermaid).arrows.map { [$0.from, $0.target] },
            plantUML.map { [$0.from, $0.target] },
            what: "The dependencies in Mermaid, beside PlantUML's"
        )
    }

    private static func checkCycle(in world: BridgeWorld, of mode: DepsMode, is names: String) throws {
        for (name, format) in textFormats {
            let cyclic = try world.dependencyGraph(of: mode, in: format).cyclic.joined(separator: ", ")
            try expect(cyclic == names, "On a cycle in \(name): \(cyclic.isEmpty ? "nothing" : cyclic).")
        }
    }
}
