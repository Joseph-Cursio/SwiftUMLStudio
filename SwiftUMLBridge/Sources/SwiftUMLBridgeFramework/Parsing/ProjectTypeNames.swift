/// The names that types have in a file, which tell a type that no closure can be passed for from one
/// that may be a function's.
struct ProjectTypeNames: Sendable {
    /// The types that the file declares or extends.
    var types: Set<String> = []
    /// What each typealias stands for.
    var typealiases: [(name: String, type: CallParameterType)] = []
    /// Generic parameters and associated types, which can stand for any type.
    var placeholders: Set<String> = []

    /// The names of types that no closure can be passed for, in all of `files`: types they declare,
    /// common ones of Swift's, and typealiases of those. Names are compared without the types around
    /// them, so one that can also mean something else isn't among them.
    static func closureless(in files: [Self]) -> Set<String> {
        let anyType = files.reduce(into: commonPlaceholders) { $0.formUnion($1.placeholders) }
        var aliases = Dictionary(grouping: files.flatMap(\.typealiases), by: \.name)
        for name in anyType { aliases[name] = nil }
        var names = files.reduce(into: common) { $0.formUnion($1.types) }
        names.subtract(anyType)
        names.subtract(aliases.keys)
        var count = -1
        while names.count != count {
            count = names.count
            for (name, meanings) in aliases {
                let canBeFunction = meanings.contains { $0.type.takesClosure(closureless: names) }
                if !canBeFunction { names.insert(name) }
            }
        }
        return names
    }

    /// The generic parameters of Swift's own types, as they are written in an extension of `Array`,
    /// `Dictionary`, `Optional`, `Result` or a publisher.
    private static let commonPlaceholders: Set<String> = [
        "Element", "Failure", "Input", "Key", "Output", "Success", "Value", "Wrapped",
    ]

    private static let common: Set<String> = [
        "Array", "ArraySlice", "Bool", "CGFloat", "Character", "ClosedRange", "Data", "Date", "Dictionary", "Double",
        "Float", "Int", "Int16", "Int32", "Int64", "Int8", "Never", "Range", "Set", "String", "Substring", "UInt",
        "UInt16", "UInt32", "UInt64", "UInt8", "URL", "UUID", "Void",
    ]
}
