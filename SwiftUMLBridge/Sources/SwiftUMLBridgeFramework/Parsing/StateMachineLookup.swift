import Foundation

/// What a file has to be read with to tell the enums of the properties that it assigns.
struct StateMachineNeeds {
    /// A property whose enum other files tell, or what stores its value.
    struct Property {
        let property: StateMachineOpenProperty
        /// The type that has it. An extension may write it as a typealias.
        let host: DeclaredTypes.Path
        /// The file that declares it.
        let home: Int
        /// Its enum.
        let stateType: DeclaredTypes.Path?
    }

    var properties: [Property] = []
    /// The outlines, one text for each file that they are of.
    var texts: [String] = []

    /// The enums, by the path of the property.
    var enums: [DeclaredTypes.Path: DeclaredTypes.Path] {
        let known = properties.compactMap { need in need.stateType.map { (need.host + [need.property.name], $0) } }
        return Dictionary(known) { first, _ in first }
    }
}

/// Finds which outlines a file has to be read with to tell the enums of the properties that it assigns (#320).
///
/// It follows the names from the property to its enum as `DeclaredTypes` does, but over all the files and only
/// roughly: what it finds is then read by that.
final class StateMachineLookup {
    typealias Path = DeclaredTypes.Path

    /// The files that tell what the paths of one property mean.
    private struct Search {
        let reader: Int
        var files: [Path: Int] = [:]
        /// Whether the reader has another type with a name that is needed, which would be mixed up with it.
        var hasClash = false
        /// Names that lead back to themselves are followed no further.
        var steps = 0

        /// Whether both can be read together, as every path means the same in them.
        func agrees(with other: Self) -> Bool {
            files.allSatisfy { path, file in other.files[path].map { $0 == file } ?? true }
        }
    }

    private enum Kind { case type, property }

    private struct Question: Hashable {
        let path: Path
        let kind: Kind
        let file: Int
    }

    private static let maximumSteps = 200
    /// More files than this that declare one type aren't one for each platform.
    private static let maximumHomes = 4

    private let files: [StateMachineProject.File]
    private let modules: StateMachineModules
    /// The files that declare each type, and those that declare each property.
    private let declaring: [Kind: [Path: [Int]]]
    /// The file that declares what a path means in another.
    private var nearest: [Question: Int?] = [:]

    init(files: [StateMachineProject.File]) {
        self.files = files
        modules = StateMachineModules(files: files)
        var types: [Path: [Int]] = [:]
        var properties: [Path: [Int]] = [:]
        for (index, file) in files.enumerated() {
            for path in Set(file.outlines.flatMap(\.declared.keys)) { types[path, default: []].append(index) }
            for path in Set(file.outlines.flatMap(\.properties.keys)) { properties[path, default: []].append(index) }
        }
        declaring = [.type: types, .property: properties]
    }

    /// What a file has to be read with. It is to be read more than once if several files declare a property that
    /// it assigns, such as one for each platform, as each may have another enum or start in another state.
    func needs(of reader: Int) -> [StateMachineNeeds] {
        var all: [StateMachineNeeds] = []
        for turn in 0..<Self.maximumHomes {
            let needs = needs(of: reader, turn: turn)
            if needs.properties.isEmpty { break }
            all.append(needs)
        }
        return all
    }

    /// The needs for the properties that more than `turn` files declare, going by that one of them.
    private func needs(of reader: Int, turn: Int) -> StateMachineNeeds {
        var needs = StateMachineNeeds()
        var all = Search(reader: reader)
        for property in files[reader].open {
            var search = Search(reader: reader)
            guard let found = find(property, turn: turn, with: &search), !search.hasClash,
                  search.files.values.contains(where: { $0 != reader }),
                  // Two properties can mean different types by one name, but they are read together.
                  search.agrees(with: all) else { continue }
            all.files.merge(search.files) { known, _ in known }
            needs.properties.append(found)
        }
        let paths = Dictionary(grouping: all.files.filter { $0.value != reader }, by: \.value)
            .mapValues { Set($0.map(\.key)) }
        needs.texts = paths.sorted { $0.key < $1.key }.map { file, paths in
            StateMachineOutline.text(of: files[file].outlines.filter { outline in
                paths.contains { outline.declared[$0] != nil || outline.properties[$0] != nil }
            })
        }
        return needs
    }

    // MARK: - Properties

    private func find(
        _ open: StateMachineOpenProperty, turn: Int, with search: inout Search
    ) -> StateMachineNeeds.Property? {
        let host = resolve(open.host, in: [], from: search.reader, with: &search) ?? open.host
        let homes = homes(ofPropertyAt: host + [open.name], from: search.reader)
        // A property of the same name as a type would be mixed up with it below.
        guard homes.indices.contains(turn), search.files[host + [open.name]] == nil else { return nil }
        let home = homes[turn]
        search.files[host + [open.name]] = home
        if home != search.reader, declaring[.type]?[host]?.contains(home) == true { search.files[host] = home }
        // What the type says of itself, such as its generic parameters.
        for length in 1...host.count {
            _ = declared(at: Array(host.prefix(length)), from: search.reader, with: &search)
        }

        findStores(of: open.name, in: host, with: &search)
        if open.isCertain {
            return StateMachineNeeds.Property(property: open, host: host, home: home, stateType: nil)
        }
        for names in properties(at: host + [open.name], in: home, from: search.reader).compactMap(\.type) {
            guard let path = resolve(names, in: host, from: home, with: &search) else { continue }
            let hasStates = declared(at: path, from: home, with: &search).contains(where: \.hasStates)
            // A type that has no states still shows that a guess at the enum was wrong.
            guard hasStates || open.isGuessed else { continue }
            return StateMachineNeeds.Property(property: open, host: host, home: home, stateType: path)
        }
        return nil
    }

    /// Finds the properties that store the value of a computed one.
    private func findStores(of name: String, in host: Path, with search: inout Search) {
        var names = [name]
        while let next = names.popLast() {
            guard let file = search.files[host + [next]] else { continue }
            for store in properties(at: host + [next], in: file, from: search.reader).flatMap(\.stores).sorted() {
                // `_phase` is also the wrapper of `phase`.
                for spelling in [store, String(store.drop { "_$".contains($0) })] {
                    let path = host + [spelling]
                    guard search.files[path] == nil,
                          let home = self.file(declaring: .property, at: path, from: file) else { continue }
                    search.files[path] = home
                    names.append(spelling)
                    break
                }
            }
        }
    }

    private func properties(at path: Path, in file: Int, from reader: Int) -> [StateMachineOutline.Property] {
        outlines(of: file, from: reader).flatMap { $0.properties[path] ?? [] }
    }

    // MARK: - Types

    /// The type that `names` mean in the type at `scope`, as `file` writes them. Nil if none of the files
    /// declares it, or if it can be any type.
    private func resolve(_ names: [String], in scope: Path, from file: Int, with search: inout Search) -> Path? {
        search.steps += 1
        guard search.steps < Self.maximumSteps, let first = names.first else { return nil }
        var found: Path? = first == "Self" && !scope.isEmpty ? scope : nil
        for length in (0...scope.count).reversed() where found == nil {
            let owner = Array(scope.prefix(length))
            let isPlaceholder = length > 0 && declared(at: owner, from: file, with: &search).contains {
                $0.placeholders.contains(first)
            }
            if isPlaceholder { return nil }
            found = member(first, of: owner, from: file, with: &search)
        }
        for name in names.dropFirst() {
            guard let owner = found else { return nil }
            found = member(name, of: owner, from: file, with: &search)
        }
        return found
    }

    /// The type `name` in the type at `path` or a superclass of it, or what it is a typealias for.
    private func member(_ name: String, of path: Path, from file: Int, with search: inout Search) -> Path? {
        search.steps += 1
        guard search.steps < Self.maximumSteps else { return nil }
        let found = path + [name]
        let declarations = declared(at: found, from: file, with: &search)
        if let aliased = declarations.compactMap(\.aliased).first {
            return resolve(aliased, in: path, from: search.files[found] ?? file, with: &search)
        }
        if !declarations.isEmpty { return found }
        guard !path.isEmpty else { return nil }
        for inherited in declared(at: path, from: file, with: &search).flatMap(\.inherited) {
            let home = search.files[path] ?? file
            guard let superclass = resolve(inherited, in: path.dropLast(), from: home, with: &search),
                  superclass != path else { continue }
            if let known = member(name, of: superclass, from: home, with: &search) { return known }
        }
        return nil
    }

    /// What is declared at `path`, as `file` sees it.
    private func declared(
        at path: Path, from file: Int, with search: inout Search
    ) -> [StateMachineOutline.Declared] {
        guard let home = search.files[path] ?? self.file(declaring: .type, at: path, from: file) else { return [] }
        search.files[path] = home
        if home != search.reader, self.file(declaring: .type, at: path, from: search.reader) == search.reader {
            search.hasClash = true
        }
        return outlines(of: home, from: search.reader).flatMap { $0.declared[path] ?? [] }
    }

    // MARK: - Files

    /// The files whose declaration of a property is meant in the file `reader`: its own, or else the nearest and
    /// those of the same module that are as near, such as one for each platform.
    private func homes(ofPropertyAt path: Path, from reader: Int) -> [Int] {
        guard let first = file(declaring: .property, at: path, from: reader) else { return [] }
        guard first != reader else { return [first] }
        let distance = sharedFolders(of: first, and: reader)
        let root = Array(path.prefix(1))
        let types = visibleFiles(declaring: .type, at: root, from: reader)
        let others = (declaring[.property]?[path] ?? []).filter { other in
            guard other != first, modules.areTogether(other, first),
                  sharedFolders(of: other, and: reader) == distance else { return false }
            // It may extend another type of the same name that only it sees.
            return file(declaring: .type, at: root, from: other).map(types.contains) ?? types.isEmpty
        }
        return others.count < Self.maximumHomes ? [first] + others : [first]
    }

    /// How many folders two files are both in.
    private func sharedFolders(of file: Int, and other: Int) -> Int {
        let folders = [file, other].map { files[$0].url.deletingLastPathComponent().pathComponents }
        return zip(folders[0], folders[1]).prefix { $0 == $1 }.count
    }

    private func outlines(of file: Int, from reader: Int) -> [StateMachineOutline] {
        file == reader ? files[file].ownOutlines : files[file].outlines
    }

    /// The file whose declaration at `path` is meant in the file `reader`, as close as it can be told: its own,
    /// or else see `DeclarationScope.nearest(among:scope:)`.
    private func file(declaring kind: Kind, at path: Path, from reader: Int) -> Int? {
        let question = Question(path: path, kind: kind, file: reader)
        if let known = nearest[question] { return known }
        let isHidden = kind == .type && files[reader].hiddenTypes.contains(path)
        let isOwn = isHidden || files[reader].ownOutlines.contains {
            kind == .type ? $0.declared[path] != nil : $0.properties[path] != nil
        }
        let found = isOwn ? reader : nearestFile(declaring: kind, at: path, from: reader)
        nearest[question] = .some(found)
        return found
    }

    private func nearestFile(declaring kind: Kind, at path: Path, from reader: Int) -> Int? {
        let visible = visibleFiles(declaring: kind, at: path, from: reader)
        return files[reader].scope.nearest(among: visible) { file in
            let access = access(of: Array(path.prefix(1)), in: file)
            return DeclarationScope(filePath: files[file].url.path, module: nil, accessibility: access)
        }
    }

    private func visibleFiles(declaring kind: Kind, at path: Path, from reader: Int) -> [Int] {
        let root = path.first.map { [$0] } ?? []
        let isNested = path.count > 1
        let rootFile = isNested ? file(declaring: .type, at: root, from: reader) : nil
        return (declaring[kind]?[path] ?? []).filter { file in
            let access = isNested ? nil : access(of: path, in: file)
            guard modules.isVisible(file, from: reader, declaring: path.first ?? "", access: access) else {
                return false
            }
            // It may extend another type of the same name.
            return !isNested || self.file(declaring: .type, at: root, from: file) == rootFile
        }
    }

    private func access(of path: Path, in file: Int) -> ElementAccessibility? {
        files[file].outlines.flatMap { $0.declared[path] ?? [] }.map(\.access).max()
    }
}
