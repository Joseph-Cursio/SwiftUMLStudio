import Gherkin
import SwiftUMLBridgeFramework

extension BridgeSteps {
    /// The steps on ER diagrams.
    static func defineEntitySteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the Core Data model {string}:") { world, context in
            try world.write(model: context.docString().content, to: context.text(at: 0))
        }
        try registry.define("the entities are:") { world, context in
            let columns = try world.entityDiagram().columns()
            // A marker the table has no column for would be left out of the documentation unnoticed.
            let hasMarker = columns.contains { !$0.marker.isEmpty }
            try check(
                columns,
                against: context.dataTable(),
                columns: [
                    Column("entity") { $0.entity },
                    Column("attribute") { $0.name },
                    Column("type") { $0.type },
                    Column("marker", isOptional: !hasMarker) { $0.marker },
                ],
                what: "The entities"
            )
        }
        try registry.define("there are no entities") { world, context in
            try context.expectNothingBelow()
            for (name, format) in textFormats {
                try check(world.entityDiagramText(in: format), is: "", what: "The \(name) ER diagram")
            }
        }
        try registry.define("the ER diagram's relationships are:") { world, context in
            try checkRelationships(in: world.entityDiagram(), are: context.docString().content)
        }
        try registry.define("the ER diagram has no relationships") { world, context in
            try context.expectNothingBelow()
            try checkRelationships(in: world.entityDiagram(), are: "")
        }
        for (name, format) in textFormats {
            try registry.define("the \(name) ER diagram is:") { world, context in
                try check(
                    world.entityDiagramText(in: format),
                    is: context.docString().content,
                    what: "The \(name) ER diagram"
                )
            }
        }
    }

    /// Checks that each format writes exactly the relationships `expected` lists, a line each, in order.
    static func checkRelationships(in diagram: EntityDiagramText, are expected: String) throws {
        for (name, drawing) in [("PlantUML", diagram.plantUML), ("Mermaid", diagram.mermaid)] {
            try expectEqual(
                rows: drawing.relationships.map { [$0] },
                expected.split(whereSeparator: \.isNewline).map { [String($0)] },
                what: "The relationships in \(name)"
            )
        }
    }
}
