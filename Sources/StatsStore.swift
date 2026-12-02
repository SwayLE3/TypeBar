import AppKit
import Observation
import Security

@MainActor
@Observable
final class StatsStore {
    /// Records du mode choisi, indexés par mode2.
    var bests: [String: PersonalBest] = [:]
    var streak: Streak?
    var last: LastResult?
    var activity: TestActivity?
    var typingStats: TypingStats?
    /// Historique des derniers tests, du plus récent au plus ancien (gardé en cache).
    var history: [LastResult] = StatsStore.loadHistory()
    var error: String?
    var isLoading = false
    var lastUpdate: Date?
    var hasKey = false

    /// ApeKey lue une seule fois dans le trousseau au lancement, puis gardée en mémoire :
    /// chaque lecture du trousseau peut déclencher une demande d'autorisation de macOS.
    @ObservationIgnored private var apeKey: String?

    /// Date du dernier chargement complet de l'historique (limite API : 30/jour avec une ApeKey).
    @ObservationIgnored private var historyFetchedAt = UserDefaults.standard.object(forKey: "historyFetchedAt") as? Date
    private static let historyRefetchInterval: TimeInterval = 60 * 60 // au plus 24 requêtes/jour
    private static let historyLimit = 200

    // MARK: Réglages (UserDefaults : rien de sensible)

    var mode: TestMode = TestMode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .time {
        didSet {
            guard mode != oldValue else { return }
            UserDefaults.standard.set(mode.rawValue, forKey: "mode")
            menuLength = Self.storedMenuLength(for: mode)
            bests = [:]
            Task { await refreshBests() }
        }
    }

    /// Longueur (mode2) dont le record s'affiche dans la barre ; nil pour quote/zen/custom.
    var menuLength: String? {
        didSet { UserDefaults.standard.set(menuLength, forKey: "menuLength.\(mode.rawValue)") }
    }

    var appearance: Appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            NSApplication.shared.appearance = appearance.nsAppearance
        }
    }

    var accent: AccentTheme = AccentTheme(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .green {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "accent") }
    }

    /// Éléments affichés dans la barre des menus. Par défaut : série + record, comme à l'origine.
    var menuItems: Set<MenuBarItem> = StatsStore.loadMenuItems() {
        didSet { UserDefaults.standard.set(menuItems.map(\.rawValue), forKey: "menuItems") }
    }

    private var loop: Task<Void, Never>?
    private let refreshInterval: Duration = .seconds(5 * 60) // toutes les 5 min (12 req/h par endpoint, limite API : 60/h)

    init() {
        MonkeytypeAPI.removeLegacyDiskCache()
        apeKey = Keychain.load()
        hasKey = apeKey != nil
        menuLength = Self.storedMenuLength(for: mode)
        NSApplication.shared.appearance = appearance.nsAppearance
        loop = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: refreshInterval)
            }
        }
    }

    /// Texte affiché dans la barre des menus, juste après le logo.
    /// macOS place toujours l'image d'un élément de barre avant son texte : le record vient donc
    /// en premier, collé au logo (qui remplace l'ancien ⌨️), puis la série et les stats globales.
    var menuTitle: String {
        guard hasKey else { return "—" }
        var parts: [String] = []
        if menuItems.contains(.best) {
            parts.append(menuBest.map { "\(Int($0.wpm.rounded()))" } ?? "—")
        }
        if menuItems.contains(.streak), let s = streak, s.length > 0 {
            parts.append("🔥\(s.length)")
        }
        if menuItems.contains(.tests), let tests = typingStats?.completedTests {
            parts.append("🏁\(Self.shortCount(tests))")
        }
        if menuItems.contains(.time), let seconds = typingStats?.timeTyping {
            parts.append("⏱️\(Self.shortDuration(seconds))")
        }
        return parts.joined(separator: " ")
    }

    /// « 842 », « 3.3k », « 12k » : court et sans espace pour la barre.
    private static func shortCount(_ count: Int) -> String {
        switch count {
        case ..<1000: "\(count)"
        case ..<10_000: String(format: "%.1fk", Double(count) / 1000).replacingOccurrences(of: ".0k", with: "k")
        default: "\(count / 1000)k"
        }
    }

    /// « 45m » sous une heure, sinon « 52h ».
    private static func shortDuration(_ seconds: Double) -> String {
        seconds < 3600 ? "\(Int(seconds / 60))m" : "\(Int(seconds / 3600))h"
    }

    /// Tests du mode choisi pour le graphique, du plus ancien au plus récent.
    var chartResults: [LastResult] {
        Array(history.filter { $0.mode == mode.rawValue }.prefix(50).reversed())
    }

    /// Record affiché dans la barre : la longueur choisie, ou le meilleur du mode s'il n'y a pas de longueurs.
    var menuBest: PersonalBest? {
        if let menuLength { return bests[menuLength] }
        return bests.values.max { $0.wpm < $1.wpm }
    }

    private static func loadMenuItems() -> Set<MenuBarItem> {
        guard let raw = UserDefaults.standard.stringArray(forKey: "menuItems") else { return [.streak, .best] }
        return Set(raw.compactMap(MenuBarItem.init(rawValue:)))
    }

    private static func loadHistory() -> [LastResult] {
        guard let data = UserDefaults.standard.data(forKey: "history") else { return [] }
        return (try? JSONDecoder().decode([LastResult].self, from: data)) ?? []
    }

    private func saveHistory() {
        UserDefaults.standard.set(try? JSONEncoder().encode(history), forKey: "history")
        UserDefaults.standard.set(historyFetchedAt, forKey: "historyFetchedAt")
    }

    private static func storedMenuLength(for mode: TestMode) -> String? {
        guard !mode.lengths.isEmpty else { return nil }
        let stored = UserDefaults.standard.string(forKey: "menuLength.\(mode.rawValue)")
        return stored.flatMap { mode.lengths.contains($0) ? $0 : nil } ?? mode.defaultLength
    }

    func setKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Keychain.save(trimmed)
        apeKey = trimmed
        hasKey = true
        Task { await refresh() }
    }

    /// Supprime l'ApeKey du trousseau et efface les stats affichées.
    func signOut() {
        Keychain.delete()
        apeKey = nil
        hasKey = false
        bests = [:]
        streak = nil
        last = nil
        activity = nil
        typingStats = nil
        history = []
        historyFetchedAt = nil
        saveHistory()
        error = nil
        lastUpdate = nil
    }

    func refresh() async {
        guard let key = apeKey else {
            error = "Add your ApeKey to get started"
            return
        }
        isLoading = true
        defer { isLoading = false }

        let api = MonkeytypeAPI(apeKey: key)
        do {
            // Les 5 requêtes partent en parallèle
            let requestedMode = mode
            async let pb = api.personalBests(mode: requestedMode)
            async let st = api.streak()
            async let la = api.lastResult()
            async let ac = api.testActivity()
            async let ts = api.typingStats()

            let newBests = try await pb
            // Le mode a pu changer pendant la requête : on ignore alors ces records
            if mode == requestedMode { bests = newBests }
            streak = try await st
            last = try await la
            activity = try await ac
            typingStats = try await ts

            error = nil
            lastUpdate = .now
            await updateHistory(api: api)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// La liste des résultats est limitée à 30 requêtes par jour avec une ApeKey : on ne la recharge
    /// qu'au plus une fois par heure, et seulement si un nouveau test est apparu. Entre deux,
    /// on ajoute simplement le dernier test (récupéré à chaque rafraîchissement) à l'historique.
    private func updateHistory(api: MonkeytypeAPI) async {
        guard let last, last.timestamp > (history.first?.timestamp ?? 0) else { return }

        let canFetch = historyFetchedAt.map { Date.now.timeIntervalSince($0) >= Self.historyRefetchInterval } ?? true
        if canFetch, let results = try? await api.recentResults(limit: Self.historyLimit) {
            history = results
            historyFetchedAt = .now
        } else {
            // Limite atteinte ou erreur : l'historique en cache reste valable, on y ajoute le dernier test
            history.insert(last, at: 0)
            history = Array(history.prefix(Self.historyLimit))
        }
        saveHistory()
    }

    /// Ne recharge que les records (changement de mode), pour ménager la limite de 60 requêtes/h.
    private func refreshBests() async {
        guard let key = apeKey else { return }
        let requestedMode = mode
        isLoading = true
        defer { isLoading = false }
        do {
            let newBests = try await MonkeytypeAPI(apeKey: key).personalBests(mode: requestedMode)
            if mode == requestedMode { bests = newBests }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Stockage de l'ApeKey dans le trousseau macOS (plutôt que UserDefaults en clair).
enum Keychain {
    private static let service = "TypeBar.apekey"

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service]
    }

    static func save(_ value: String) {
        SecItemDelete(baseQuery as CFDictionary)
        var add = baseQuery
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    static func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
