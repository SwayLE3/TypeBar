import Charts
import SwiftUI

/// Courbe des wpm sur les derniers tests du mode choisi, avec la moyenne en pointillés.
struct ProgressChart: View {
    /// Du plus ancien au plus récent.
    let results: [LastResult]
    let mode: TestMode
    var tint: Color = .green

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if results.count < 2 {
                Text("Not enough recent \(mode.rawValue) tests for a progress chart")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                let average = results.map(\.wpm).reduce(0, +) / Double(results.count)
                Text("Last \(results.count) \(mode.rawValue) tests · avg \(Int(average.rounded())) wpm")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Chart {
                    ForEach(Array(results.enumerated()), id: \.offset) { index, result in
                        LineMark(x: .value("Test", index), y: .value("WPM", result.wpm))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(tint)
                    }
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .chartXAxis(.hidden)
                .chartXScale(domain: 0...(results.count - 1))
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) {
                        AxisGridLine()
                        AxisValueLabel().font(.system(size: 9))
                    }
                }
                .frame(height: 70)
            }
        }
    }
}
