import SwiftUI

/// Calendrier d'activité façon GitHub : une colonne par semaine, une case par jour.
/// Défile horizontalement sur ~1 an, en commençant calé sur les semaines les plus récentes.
struct ActivityGraph: View {
    let activity: TestActivity
    var tint: Color = .green

    private let cell: CGFloat = 8
    private let gap: CGFloat = 2

    /// Monkeytype compte les jours en UTC : on fait tous les calculs de dates en UTC
    /// pour ne pas décaler les cases, mais avec le premier jour de semaine local.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }()

    var body: some View {
        let days = activity.days(calendar: Self.calendar)
        let weeks = Self.weeks(days)
        let maxCount = days.map(\.count).max() ?? 0
        let total = days.reduce(0) { $0 + $1.count }
        let activeDays = days.filter { $0.count > 0 }.count

        VStack(alignment: .leading, spacing: 6) {
            Text("\(total) tests · \(activeDays) active days in the last year")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 3) {
                    monthLabels(weeks)
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(weeks.indices, id: \.self) { index in
                            VStack(spacing: gap) {
                                ForEach(0..<7, id: \.self) { row in
                                    square(weeks[index][row], maxCount: maxCount)
                                }
                            }
                        }
                    }
                }
            }
            .defaultScrollAnchor(.trailing)

            legend
        }
    }

    // MARK: - Sous-vues

    @ViewBuilder
    private func square(_ day: ActivityDay?, maxCount: Int) -> some View {
        if let day {
            RoundedRectangle(cornerRadius: 2)
                .fill(color(for: day.count, maxCount: maxCount))
                .frame(width: cell, height: cell)
                .help("\(day.count) test\(day.count > 1 ? "s" : "") · \(day.date.formatted(Self.dayFormat))")
        } else {
            Color.clear.frame(width: cell, height: cell)
        }
    }

    private func monthLabels(_ weeks: [[ActivityDay?]]) -> some View {
        let width = CGFloat(weeks.count) * (cell + gap) - gap
        return ZStack(alignment: .topLeading) {
            ForEach(Self.monthStarts(weeks), id: \.week) { label in
                let x = CGFloat(label.week) * (cell + gap)
                Text(label.date.formatted(Self.monthFormat))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    // Dans les dernières colonnes, le mois est calé sur le bord droit du graphe
                    // pour ne pas être coupé (ex. « Dec » au début de décembre)
                    .frame(width: max(width - x, 0), alignment: label.week >= weeks.count - 3 ? .trailing : .leading)
                    .offset(x: x)
            }
        }
        .frame(width: width, height: 11, alignment: .topLeading)
    }

    private var legend: some View {
        HStack(spacing: gap) {
            Spacer()
            Text("Less").padding(.trailing, 2)
            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(level: level))
                    .frame(width: cell, height: cell)
            }
            Text("More").padding(.leading, 2)
        }
        .font(.system(size: 9))
        .foregroundStyle(.secondary)
    }

    // MARK: - Couleurs

    /// 5 niveaux comme GitHub : vide, puis 4 intensités relatives au jour le plus chargé.
    private func color(for count: Int, maxCount: Int) -> Color {
        guard count > 0, maxCount > 0 else { return color(level: 0) }
        let level = Int((Double(count) / Double(maxCount) * 4).rounded(.up))
        return color(level: min(max(level, 1), 4))
    }

    private func color(level: Int) -> Color {
        switch level {
        case 0: Color.secondary.opacity(0.15)
        case 1: tint.opacity(0.35)
        case 2: tint.opacity(0.55)
        case 3: tint.opacity(0.8)
        default: tint
        }
    }

    // MARK: - Calendrier

    private static let dayFormat = Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt)
    private static let monthFormat = Date.FormatStyle(timeZone: .gmt).month(.abbreviated)

    /// Regroupe les jours en semaines de 7 cases (nil = hors période).
    private static func weeks(_ days: [ActivityDay]) -> [[ActivityDay?]] {
        var weeks: [[ActivityDay?]] = []
        var current: [ActivityDay?] = []
        for day in days {
            if current.isEmpty {
                let weekday = calendar.component(.weekday, from: day.date)
                current = Array(repeating: nil, count: (weekday - calendar.firstWeekday + 7) % 7)
            }
            current.append(day)
            if current.count == 7 {
                weeks.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            weeks.append(current + Array(repeating: nil, count: 7 - current.count))
        }
        return weeks
    }

    /// Semaines qui contiennent un 1er du mois, espacées d'au moins 3 colonnes pour ne pas se chevaucher.
    private static func monthStarts(_ weeks: [[ActivityDay?]]) -> [(week: Int, date: Date)] {
        var labels: [(week: Int, date: Date)] = []
        for (index, week) in weeks.enumerated() {
            guard let first = week.compactMap({ $0 }).first(where: { calendar.component(.day, from: $0.date) == 1 }),
                  index - (labels.last?.week ?? -3) >= 3 else { continue }
            labels.append((index, first.date))
        }
        return labels
    }
}

struct ActivityDay {
    let date: Date
    let count: Int
}

extension TestActivity {
    /// Un élément par jour, sur les 53 dernières semaines au plus, jusqu'à aujourd'hui inclus.
    func days(calendar: Calendar, today: Date = .now) -> [ActivityDay] {
        let last = calendar.startOfDay(for: Date(timeIntervalSince1970: lastDay / 1000))
        var days = testsByDays.enumerated().compactMap { index, count in
            calendar.date(byAdding: .day, value: index - (testsByDays.count - 1), to: last)
                .map { ActivityDay(date: $0, count: count ?? 0) }
        }
        // L'API s'arrête au dernier jour ayant des données cette année : on complète jusqu'à aujourd'hui
        let end = calendar.startOfDay(for: today)
        while let lastDate = days.last?.date, lastDate < end,
              let next = calendar.date(byAdding: .day, value: 1, to: lastDate) {
            days.append(ActivityDay(date: next, count: 0))
        }
        return Array(days.suffix(53 * 7))
    }
}
