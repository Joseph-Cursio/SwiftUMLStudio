/// Which files declare a type, for `ERModelLookup`.
struct ERTypeIndex {
    let files: [ERModelFile]
    /// The files that declare a type whose path starts with this name.
    private var declaring: [String: Set<Int>] = [:]
    /// The names of the typealiases for a type with this name.
    private var aliases: [String: Set<String>] = [:]

    init(_ files: [ERModelFile]) {
        self.files = files
        for (index, file) in files.enumerated() {
            for (path, declarations) in file.outlines.flatMap(\.declared) {
                declaring[path.first ?? "", default: []].insert(index)
                for target in declarations.compactMap(\.aliased?.last) {
                    aliases[target, default: []].insert(path.last ?? "")
                }
            }
        }
    }

    /// The other files that can declare a type whose path has only `names`, those nearest to the file at `index`
    /// in the folders first.
    func files(declaring names: Set<String>, nearestTo index: Int) -> [Int] {
        let others = names.reduce(into: Set<Int>()) { $0.formUnion(declaring[$1] ?? []) }.subtracting([index])
        return others.map { (nearness: files[index].nearness(to: files[$0]), file: $0) }
            .sorted { ($1.nearness, $0.file) < ($0.nearness, $1.file) }
            .map(\.file)
    }

    /// `names`, and those of their typealiases, as `extension Current` can declare what is in `SchemaV2`.
    func withAliases(_ names: Set<String>) -> Set<String> {
        names.reduce(into: names) { $0.formUnion(aliases[$1] ?? []) }
    }
}
