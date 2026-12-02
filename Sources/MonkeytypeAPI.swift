import Foundation

// Toutes les réponses de l'API Monkeytype ont la forme { "message": "...", "data": ... }
struct APIResponse<T: Decodable>: Decodable {
    let message: String
    let data: T?
}

struct PersonalBest: Decodable {
    let wpm: Double
    let acc: Double
    let consistency: Double?
    let language: String?
    let timestamp: Double?
}

struct Streak: Decodable {
    let length: Int
    let maxLength: Int
    let lastResultTimestamp: Double?
}

/// Un résultat de test (dernier test, ou historique pour le graphique de progression).
/// Codable pour garder l'historique en cache entre deux lancements.
struct LastResult: Codable {
    let wpm: Double
    let acc: Double
    let mode: String
    let mode2: String
    let timestamp: Double
}

/// Nombre de tests par jour sur ~1 an. Le dernier élément de `testsByDays` correspond à `lastDay`
/// (timestamp en ms, début de journée UTC) ; `null` = aucun test ce jour-là.
struct TestActivity: Decodable {
    let testsByDays: [Int?]
    let lastDay: Double
}

/// Stats globales du compte (champs optionnels côté API).
struct TypingStats: Decodable {
    let completedTests: Int?
    let startedTests: Int?
    /// En secondes.
    let timeTyping: Double?
}

enum MonkeytypeError: LocalizedError {
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .http(401), .http(470), .http(471), .http(472):
            return "Invalid or inactive ApeKey"
        case .http(429):
            return "Too many requests, try again later"
        case .http(let code):
            return "API error (\(code))"
        }
    }
}

struct MonkeytypeAPI {
    let apeKey: String
    private let base = URL(string: "https://api.monkeytype.com")!

    /// Session sans cache disque. Quand l'espace disque manque, macOS (CacheDelete) ferme les apps
    /// sandboxées pour vider leur dossier Caches, sans les relancer : TypeBar « disparaissait ».
    /// Les réponses de l'API sont toujours redemandées, un cache HTTP ne servait à rien.
    private static let session = URLSession(configuration: .ephemeral)

    /// Supprime le cache HTTP laissé par les anciennes versions (Caches/<bundle id>/Cache.db).
    static func removeLegacyDiskCache() {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
              let bundleID = Bundle.main.bundleIdentifier else { return }
        try? FileManager.default.removeItem(at: caches.appendingPathComponent(bundleID))
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T? {
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }

        var request = URLRequest(url: comps.url!)
        request.setValue("ApeKey \(apeKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15

        let (data, response) = try await Self.session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw MonkeytypeError.http(code) }

        return try JSONDecoder().decode(APIResponse<T>.self, from: data).data
    }

    /// Meilleurs scores d'un mode, toutes langues confondues, indexés par mode2
    /// ("15", "60"… pour time, id de citation pour quote, "zen", "custom").
    /// Sans mode2, l'API renvoie tout le mode en une seule requête.
    func personalBests(mode: TestMode) async throws -> [String: PersonalBest] {
        let pbs: [String: PersonalBestList]? = try await get(
            "users/personalBests",
            query: [.init(name: "mode", value: mode.rawValue)]
        )
        return pbs?.compactMapValues { $0.items.max { $0.wpm < $1.wpm } } ?? [:]
    }

    func streak() async throws -> Streak? {
        try await get("users/streak")
    }

    func typingStats() async throws -> TypingStats? {
        try await get("users/stats")
    }

    /// Derniers résultats, du plus récent au plus ancien.
    /// Attention : limité à 30 requêtes par jour avec une ApeKey.
    func recentResults(limit: Int) async throws -> [LastResult] {
        let results: [LastResult]? = try await get("results", query: [.init(name: "limit", value: String(limit))])
        return (results ?? []).sorted { $0.timestamp > $1.timestamp }
    }

    func testActivity() async throws -> TestActivity? {
        try await get("users/currentTestActivity")
    }

    func lastResult() async throws -> LastResult? {
        do {
            return try await get("results/last")
        } catch MonkeytypeError.http(404) {
            // L'API répond 404 "No last result found" quand le compte n'a encore aucun test
            return nil
        }
    }
}

/// Le contrat (packages/contracts) annonce un seul PersonalBest, mais le backend renvoie
/// `personalBests[mode][mode2]` tel quel, c.-à-d. un tableau (un PB par langue/difficulté).
/// On accepte les deux formes.
private struct PersonalBestList: Decodable {
    let items: [PersonalBest]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let array = try? container.decode([PersonalBest].self) {
            items = array
        } else {
            items = [try container.decode(PersonalBest.self)]
        }
    }
}
