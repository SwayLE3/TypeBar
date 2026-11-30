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
    var error: String?
    var isLoading = false
    var lastUpdate: Date?
    var hasKey = false

    /// ApeKey lue une seule fois dans le trousseau au lancement, puis gardée en mémoire :
    /// chaque lecture du trousseau peut déclencher une demande d'autorisation de macOS.
    @ObservationIgnored private var apeKey: String?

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

    private var loop: Task<Void, Never>?
    private let refreshInterval: Duration = .seconds(5 * 60) // toutes les 5 min (12 req/h par endpoint, limite API : 60/h)

    init() {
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

    /// Texte affiché directement dans la barre des menus.
    var menuTitle: String {
        guard hasKey else { return "⌨️ —" }
        let wpm = menuBest.map { "\(Int($0.wpm.rounded()))" } ?? "—"
        if let s = streak, s.length > 0 {
            return "🔥\(s.length) ⌨️\(wpm)"
        }
        return "⌨️ \(wpm)"
    }

    /// Record affiché dans la barre : la longueur choisie, ou le meilleur du mode s'il n'y a pas de longueurs.
    var menuBest: PersonalBest? {
        if let menuLength { return bests[menuLength] }
        return bests.values.max { $0.wpm < $1.wpm }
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
            // Les 4 requêtes partent en parallèle
            let requestedMode = mode
            async let pb = api.personalBests(mode: requestedMode)
            async let st = api.streak()
            async let la = api.lastResult()
            async let ac = api.testActivity()

            let newBests = try await pb
            // Le mode a pu changer pendant la requête : on ignore alors ces records
            if mode == requestedMode { bests = newBests }
            streak = try await st
            last = try await la
            activity = try await ac

            error = nil
            lastUpdate = .now
        } catch {
            self.error = error.localizedDescription
        }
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
