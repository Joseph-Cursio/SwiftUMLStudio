/// What one type, extension or typealias at the top of a file tells the other files of a state machine: the
/// types and properties in it, without the code (#320).
///
/// It is kept as text, as a syntax node keeps the whole file it is from in memory. `StateMachineDeclarations`
/// reads the text as it reads the file with the function. The rest says which outlines a file needs.
struct StateMachineOutline {
    /// The names of the types around a type or property, then its own.
    typealias Path = DeclaredTypes.Path

    /// A type, typealias or associated type that is declared in the outline.
    struct Declared {
        var access: ElementAccessibility = .internal
        /// Whether it is an enum whose cases can be states.
        var hasStates = false
        /// The names of its generic parameters and associated types, which can stand for any type.
        var placeholders: Set<String> = []
        /// What a typealias is for, by its names.
        var aliased: [String]?
        /// What is written first after the name of a class, which may be its superclass.
        var inherited: [[String]] = []
    }

    struct Property {
        /// The names of its type. Nil if they can't be read.
        var type: [String]?
        /// The properties that store its value, if it is computed.
        var stores: Set<String> = []
    }

    /// A clause of an `#if`. `index` tells it from the others of the file.
    struct Clause {
        let index: Int
        let condition: String
    }

    /// The `#if` clauses around it, from the outermost in.
    let clauses: [Clause]
    let text: String
    let declared: [Path: [Declared]]
    let properties: [Path: [Property]]

    /// The text of several outlines of one file, in the order of the file. Those that are in one clause of an
    /// `#if` there are in one here.
    static func text(of outlines: some Collection<Self>, inside depth: Int = 0) -> String {
        var texts: [String] = []
        var rest = outlines[...]
        while let first = rest.first {
            guard first.clauses.count > depth else {
                texts.append(first.text)
                rest = rest.dropFirst()
                continue
            }
            let clause = first.clauses[depth]
            let together = rest.prefix { $0.clauses.count > depth && $0.clauses[depth].index == clause.index }
            texts.append("#if \(clause.condition)\n\(text(of: together, inside: depth + 1))\n#endif")
            rest = rest.dropFirst(together.count)
        }
        return texts.joined(separator: "\n")
    }
}
