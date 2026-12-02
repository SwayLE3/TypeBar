import SwiftUI

/// Mode de test Monkeytype dont on affiche les records.
enum TestMode: String, CaseIterable, Identifiable {
    case time, words, quote, zen, custom

    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// Longueurs standard (mode2) affichées dans le panneau.
    /// Vide = un seul record pour tout le mode (quote : mode2 est l'id de la citation).
    var lengths: [String] {
        switch self {
        case .time: ["15", "30", "60", "120"]
        case .words: ["10", "25", "50", "100"]
        case .quote, .zen, .custom: []
        }
    }

    /// Longueur utilisée par défaut pour le record affiché dans la barre des menus.
    var defaultLength: String? {
        switch self {
        case .time: "60"
        case .words: "25"
        case .quote, .zen, .custom: nil
        }
    }

    func label(for length: String) -> String {
        self == .time ? "\(length) s" : "\(length) words"
    }
}

/// Ce qu'on peut afficher dans la barre des menus.
enum MenuBarItem: String, CaseIterable, Identifiable {
    case streak, best, tests, time

    var id: Self { self }

    var title: String {
        switch self {
        case .streak: "🔥 Streak"
        case .best: "Best"
        case .tests: "🏁 Tests"
        case .time: "⏱️ Time typing"
        }
    }
}

/// Apparence du panneau : celle du système, ou forcée en clair/sombre.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }
    var title: String { rawValue.capitalized }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Couleur d'accent du panneau et du graphe d'activité.
enum AccentTheme: String, CaseIterable, Identifiable {
    case green, yellow, orange, pink, purple, blue, monochrome

    var id: Self { self }
    var title: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .green: .green
        case .yellow: .yellow
        case .orange: .orange
        case .pink: .pink
        case .purple: .purple
        case .blue: .blue
        // Noir en clair, blanc en sombre : le graphe devient une échelle de gris
        case .monochrome: .primary
        }
    }

    /// Teinte des contrôles (interrupteur, boutons) : en monochrome, `.primary` rendrait
    /// l'interrupteur blanc sur blanc en mode sombre, on prend donc un gris neutre.
    var controlTint: Color {
        self == .monochrome ? .gray : color
    }
}
