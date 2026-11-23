import Foundation

/// One match of the search across all repositories and branches (POST /api/codecommit/search).
struct CodeCommitSearchHit: Codable, Identifiable, Hashable {
    enum Kind: String, Codable {
        case repository, branch, folder, file, content
    }

    let repository: String
    let kind: Kind
    /// File / folder path, or the branch name.
    let path: String
    var branches: [String]
    /// `content` hits: the line and its text.
    var line: Int?
    var text: String?

    var id: String { "\(repository)|\(kind.rawValue)|\(path)|\(line ?? 0)" }
}

/// A page of the search; `cursor` asks for the next one (nil = finished).
struct CodeCommitSearchPage: Codable {
    let hits: [CodeCommitSearchHit]
    let cursor: String?
    let repositoriesDone: Int
    let repositoriesTotal: Int
    let repository: String?
    let skipped: Int
}

/// The search's parameters (next to its text box).
struct CodeCommitSearchOptions: Equatable {
    enum Target: String, CaseIterable {
        case repository, branch, folder, file
    }

    /// File types offered in the File types box (any other can be typed in).
    static let fileTypes = [
        "ts", "tsx", "js", "jsx", "mjs", "json", "yaml", "yml", "xml", "md", "txt", "html", "css", "scss",
        "py", "java", "kt", "kts", "go", "rs", "cs", "swift", "rb", "php", "c", "cpp", "h", "sql",
        "sh", "ps1", "tf", "tfvars", "hcl", "gradle", "properties", "toml", "ini", "env", "conf",
        "csv", "graphql", "proto", "vue", "dockerfile", "makefile",
    ]

    var defaultBranchOnly = false
    var includesContents = false
    var matchCase = false
    var wholeWord = false
    /// What names to match; all by default.
    var targets = Set(Target.allCases.map(\.rawValue))
    /// Only these file types; empty = all.
    var fileTypes: Set<String> = []
    /// Only these repositories; empty = all.
    var repositories: Set<String> = []
    /// Comma separated folder / file names or paths: "node_modules, dist".
    var exclude = ""

    var hasTarget: Bool { includesContents || !targets.isEmpty }

    /// "*.TS" / ".ts" / " ts " -> "ts".
    static func normalizedFileType(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespaces).lowercased()
        while value.hasPrefix("*") || value.hasPrefix(".") { value.removeFirst() }
        return value
    }

    var asJSON: [String: Any] {
        [
            "branches": defaultBranchOnly ? "default" : "all",
            "contents": includesContents,
            "targets": Dictionary(uniqueKeysWithValues: Target.allCases.map { ($0.rawValue, targets.contains($0.rawValue)) }),
            "matchCase": matchCase,
            "wholeWord": wholeWord,
            "extensions": fileTypes.sorted(),
            "exclude": exclude.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            "repositories": repositories.sorted(),
        ]
    }
}

/// Where a search result (or its menu) wants to go in the CodeCommit screen.
struct CodeCommitOpenRequest: Equatable {
    let id = UUID()
    let repository: String
    /// Nil = the repository's default branch.
    var branch: String?
    /// A file or folder to show on the Files tab.
    var path: String?
    var isFolder = false
}
