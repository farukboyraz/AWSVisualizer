import Foundation

/// Text of the CodeCommit search and the repository header.
extension AppLanguage {
    private func c(_ en: String, _ tr: String) -> String { self == .tr ? tr : en }

    // MARK: Search

    var ccSearchTitle: String { c("Search everywhere", "Her yerde ara") }
    var ccSearchPrompt: String { c("Repository, branch, folder or file…", "Repo, branch, klasör ya da dosya…") }
    var ccSearchRun: String { c("Search", "Ara") }
    var ccSearchStop: String { c("Stop", "Durdur") }
    var ccSearchMinimum: String { c("Type at least 3 characters", "En az 3 karakter yazın") }
    var ccSearchNoTarget: String { c("Choose at least one thing to search", "Aranacak en az bir şey seçin") }
    var ccAllBranches: String { c("All branches", "Tüm branch") }
    var ccDefaultBranchOnly: String { c("Default", "Varsayılan") }
    var ccWithoutContent: String { c("No content", "İçerik hariç") }
    var ccWithContent: String { c("With content", "İçerik dahil") }
    var ccContentHelp: String { c("Also reads text files up to 1 MB; slower.", "1 MB'a kadar metin dosyalarını da okur; daha yavaştır.") }
    var ccMatchCase: String { c("Match case", "Büyük/küçük harfe duyarlı") }
    var ccWholeWord: String { c("Whole word", "Tam kelime") }
    var ccSearchIn: String { c("Search in", "Aranacaklar") }
    var ccSearchInNothing: String { c("Search in: nothing", "Aranacak: hiçbiri") }
    var ccAllFileTypes: String { c("All file types", "Tüm dosya türleri") }
    var ccAllRepositories: String { c("All repositories", "Tüm repolar") }
    var searchLeaveTitle: String { c("The search is still running", "Arama hâlâ devam ediyor") }
    var searchLeaveMessage: String {
        c("\"Search everywhere\" is still reading repositories, which keeps the app busy. Let it continue in the background, or stop it?",
          "Detaylı arama hâlâ repoları tarıyor ve uygulamayı meşgul ediyor. Arkada devam etsin mi, yoksa durdurulsun mu?")
    }
    var searchLeaveContinue: String { c("Continue", "Devam et") }
    var searchLeaveStop: String { c("Stop", "Durdur") }
    var ccMatchCaseHelp: String {
        c("Aa · Exact upper / lower case\nOn: searching \"Payment\" finds only \"Payment\" - not \"payment\" or \"PAYMENT\".\nOff: all three are found.",
          "Aa · Büyük/küçük harf birebir aynı olsun\nAçık: \"Payment\" ararsan yalnızca \"Payment\" bulunur; \"payment\" ve \"PAYMENT\" bulunmaz.\nKapalı: üçü de bulunur.")
    }
    var ccWholeWordHelp: String {
        c("ab · Whole words only\nOn: searching \"pay\" finds only \"pay\" written on its own - not the \"pay\" inside \"payment\" or \"prepay\".\nOff: it's found inside other words too.",
          "ab · Sadece tam kelime\nAçık: \"pay\" ararsan yalnızca tek başına yazılmış \"pay\" bulunur; \"payment\" ya da \"prepay\" içindeki \"pay\" bulunmaz.\nKapalı: başka kelimelerin içinde geçenler de bulunur.")
    }
    var ccExcludeHelp: String { c("Folders or files with these names (or paths like src/gen) are skipped entirely, separated by commas.", "Bu adlardaki (ya da src/gen gibi yollardaki) klasör ve dosyalar hiç taranmaz; virgülle ayırın.") }
    var ccPreviewOpen: String { c("Open in repository", "Repoda aç") }
    var ccPreviewClose: String { c("Close preview", "Önizlemeyi kapat") }
    var ccDoubleClickHint: String { c("Click: preview · Double-click: open in its repository", "Tık: önizleme · Çift tık: reposunda aç") }
    var ccTargetRepository: String { c("Repository", "Repo") }
    var ccTargetBranch: String { c("Branch", "Branch") }
    var ccTargetFolder: String { c("Folder", "Klasör") }
    var ccTargetFile: String { c("File", "Dosya") }
    var ccExcludePrompt: String { c("Exclude: node_modules, dist", "Hariç: node_modules, dist") }
    var ccSearchEmptyPrompt: String { c("Type what you're looking for and press Search.", "Aradığınızı yazıp Ara'ya basın.") }
    var ccSearchNoResults: String { c("Nothing found", "Sonuç bulunamadı") }
    func ccSearchProgress(done: Int, total: Int) -> String { c("\(done) / \(total) repositories", "\(done) / \(total) repo") }
    func ccSearchResults(_ n: Int) -> String { n == 1 ? c("1 result", "1 sonuç") : c("\(n) results", "\(n) sonuç") }
    func ccSearchSkipped(_ n: Int) -> String { c("\(n) couldn't be read", "\(n) tanesi okunamadı") }
    func ccSearchTruncated(_ n: Int) -> String { c("Stopped at \(n) results - narrow the search", "\(n) sonuçta durduruldu - aramayı daraltın") }
    func ccMoreBranches(_ n: Int) -> String { "+\(n)" }
    func ccLine(_ n: Int) -> String { c("line \(n)", "satır \(n)") }

    // MARK: Result menu

    var ccOpen: String { c("Open", "Aç") }
    func ccOpenIn(_ branch: String) -> String { c("Open in \(branch)", "\(branch) içinde aç") }
    var ccOpenInBranch: String { c("Open in branch", "Branch içinde aç") }
    var ccGoToRepository: String { c("Go to repository", "Repoya git") }
    func ccGoToBranchNamed(_ branch: String) -> String { c("Go to branch \(branch)", "\(branch) branch'ine git") }
    var ccGoToBranch: String { c("Go to branch", "Branch'e git") }
    var ccCopyPath: String { c("Copy path", "Yolu kopyala") }
    var ccCopyRepository: String { c("Copy repository name", "Repo adını kopyala") }
    var ccCopyBranch: String { c("Copy branch name", "Branch adını kopyala") }
    var ccCopyReference: String { c("Copy repository/branch/path", "Repo/branch/yol kopyala") }
    var ccCopyLine: String { c("Copy line", "Satırı kopyala") }

    // MARK: Repository header

    var ccDescription: String { c("Description", "Açıklama") }
    var ccDefaultBranch: String { c("Default branch", "Varsayılan branch") }
    var ccBranches: String { c("Branches", "Branch'ler") }
    var ccRepositoryId: String { c("Repository ID", "Repo ID") }
    var ccCloneUrl: String { c("Clone URL (HTTPS)", "Clone URL (HTTPS)") }
    var ccCreated: String { c("Created", "Oluşturulma") }
    var ccLastModified: String { c("Last modified", "Son değişiklik") }
    var ccTags: String { c("Tags", "Etiketler") }
    var ccRefresh: String { c("Refresh", "Yenile") }

    // MARK: Pull requests

    var ccOpenPullRequests: String { c("Open", "Açık") }
    var ccClosedPullRequests: String { c("Closed", "Kapalı") }
    var ccNoMatchingPullRequests: String { c("No matching pull requests", "Eşleşen pull request yok") }
    func ccPullRequestCount(_ n: Int) -> String { n == 1 ? "1 pull request" : "\(n) pull requests" }
}
