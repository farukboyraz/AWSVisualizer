import Foundation

/// A line of the results tree: a folder, a file, a matching line, a branch or the repository itself.
struct CodeCommitSearchNode: Identifiable {
    enum Kind { case repository, branch, folder, file, line }

    let id: String
    let kind: Kind
    let repository: String
    let name: String
    /// File / folder path, or the branch name.
    let path: String
    let branches: [String]
    /// The folder / file itself matched (not only something under it).
    var isMatch = false
    var line: Int?
    var text: String?
    var children: [CodeCommitSearchNode] = []
    /// Files under a folder.
    var fileCount = 0
}

/// Turns one repository's flat matches into its tree: folders first, then files, each by name.
enum CodeCommitSearchTree {
    static func nodes(repository: String, hits: [CodeCommitSearchHit]) -> [CodeCommitSearchNode] {
        let builder = Builder(repository: repository)
        hits.forEach(builder.add)
        return builder.build()
    }

    /// The usual long-lived branches first, then by name.
    static func sortedBranches(_ branches: [String]) -> [String] {
        let first = ["main", "master", "develop", "dev"]
        return branches.sorted { a, b in
            let (x, y) = (first.firstIndex(of: a) ?? first.count, first.firstIndex(of: b) ?? first.count)
            return x == y ? a.localizedStandardCompare(b) == .orderedAscending : x < y
        }
    }
}

private final class Builder {
    private final class Entry {
        let name: String
        let path: String
        var isMatch = false
        var branches = Set<String>()
        var folders: [String: Entry] = [:]
        var files: [String: Entry] = [:]
        var lines: [CodeCommitSearchHit] = []
        init(name: String, path: String) { self.name = name; self.path = path }
    }

    private let repository: String
    private let root = Entry(name: "", path: "")
    private var top: [CodeCommitSearchNode] = []

    init(repository: String) { self.repository = repository }

    func add(_ hit: CodeCommitSearchHit) {
        switch hit.kind {
        case .repository:
            top.append(CodeCommitSearchNode(id: hit.id, kind: .repository, repository: repository, name: repository, path: "", branches: []))
        case .branch:
            top.append(CodeCommitSearchNode(id: hit.id, kind: .branch, repository: repository, name: hit.path, path: hit.path, branches: hit.branches))
        case .folder, .file, .content:
            let parts = hit.path.split(separator: "/").map(String.init)
            guard let last = parts.last else { return }
            var entry = root
            var path = ""
            for part in parts.dropLast() {
                path = path.isEmpty ? part : "\(path)/\(part)"
                entry.branches.formUnion(hit.branches)
                entry = child(of: entry, in: \.folders, name: part, path: path)
            }
            entry.branches.formUnion(hit.branches)
            let target = child(of: entry, in: hit.kind == .folder ? \.folders : \.files, name: last, path: hit.path)
            target.branches.formUnion(hit.branches)
            if hit.kind == .content { target.lines.append(hit) } else { target.isMatch = true }
        }
    }

    private func child(of parent: Entry, in list: ReferenceWritableKeyPath<Entry, [String: Entry]>, name: String, path: String) -> Entry {
        if let known = parent[keyPath: list][name] { return known }
        let entry = Entry(name: name, path: path)
        parent[keyPath: list][name] = entry
        return entry
    }

    private func sorted(_ entries: [String: Entry]) -> [Entry] {
        entries.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func nodes(in entry: Entry) -> [CodeCommitSearchNode] {
        let folders = sorted(entry.folders).map { folder -> CodeCommitSearchNode in
            let children = nodes(in: folder)
            return CodeCommitSearchNode(
                id: "\(repository)|d|\(folder.path)", kind: .folder, repository: repository, name: folder.name, path: folder.path,
                branches: CodeCommitSearchTree.sortedBranches(Array(folder.branches)), isMatch: folder.isMatch, children: children,
                fileCount: children.reduce(0) { $0 + ($1.kind == .file ? 1 : $1.fileCount) }
            )
        }
        let files = sorted(entry.files).map { file -> CodeCommitSearchNode in
            let branches = CodeCommitSearchTree.sortedBranches(Array(file.branches))
            let lines = file.lines.sorted { ($0.line ?? 0) < ($1.line ?? 0) }.map { hit in
                CodeCommitSearchNode(id: hit.id, kind: .line, repository: repository, name: file.name, path: file.path, branches: hit.branches, line: hit.line, text: hit.text)
            }
            return CodeCommitSearchNode(id: "\(repository)|f|\(file.path)", kind: .file, repository: repository, name: file.name, path: file.path, branches: branches, isMatch: file.isMatch, children: lines)
        }
        return folders + files
    }

    func build() -> [CodeCommitSearchNode] { top + nodes(in: root) }
}
