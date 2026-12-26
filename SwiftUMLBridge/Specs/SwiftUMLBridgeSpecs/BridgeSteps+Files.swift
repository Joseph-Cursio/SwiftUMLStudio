import Gherkin

extension BridgeSteps {
    /// The steps on which files are read.
    static func defineFileSteps(in registry: inout StepRegistry<BridgeWorld>) throws {
        try registry.define("the files:") { world, context in
            let table = try context.dataTable()
            try expectEqual(table.header ?? [], ["file"], what: "The columns of the table")
            try world.list(table.rows.dropFirst().flatMap(\.self))
        }
        try registry.define("the files read are:") { world, context in
            try checkFiles(in: world, from: "", against: context)
        }
        try registry.define("the files read from {string} are:") { world, context in
            try checkFiles(in: world, from: context.text(at: 0), against: context)
        }
        try registry.define("no files are read from {string}") { world, context in
            try context.expectNothingBelow()
            let files = try world.filesRead(from: context.text(at: 0))
            try expect(files.isEmpty, "The files are: \(files.joined(separator: ", ")).")
        }
    }

    private static func checkFiles(in world: BridgeWorld, from paths: String, against context: StepContext) throws {
        try check(
            world.filesRead(from: paths),
            against: context.dataTable(),
            columns: [Column("file") { $0 }],
            what: "The files read"
        )
    }
}
