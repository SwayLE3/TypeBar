import SwiftUI
import ServiceManagement

@main
struct TypeBarApp: App {
    @State private var store = StatsStore()

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(store)
        } label: {
            // Image + texte dans un HStack : c'est la seule combinaison que la barre des menus
            // affiche correctement (une image insérée dans un Text y est ignorée)
            HStack(spacing: 2) {
                Image("MenuBarIcon")
                if !store.menuTitle.isEmpty {
                    Text(store.menuTitle)
                }
            }
        }
        .menuBarExtraStyle(.window) // un vrai panneau au clic, pas un simple menu
    }
}

struct PopoverView: View {
    @Environment(StatsStore.self) private var store
    @State private var keyInput = ""
    @State private var editingKey = false
    @State private var showingSettings = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if showingSettings {
                settingsForm
            } else if !store.hasKey || editingKey {
                keyForm
            } else {
                stats
            }

            if let error = store.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            Divider()
            footer
        }
        .padding()
        .frame(width: 280)
        .tint(store.accent.controlTint)
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            Text("Monkeytype").font(.headline)
            Spacer()
            if store.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Button { Task { await store.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh")
            }
            Button { showingSettings.toggle() } label: {
                Image(systemName: showingSettings ? "gearshape.fill" : "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
        }
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect your Monkeytype account")
                .font(.subheadline.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text("1. Open your Ape Keys (sign in if needed)")
                Text("2. Click “generate new key”, then activate it")
                Text("3. Copy the key and come back here")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Button {
                NSWorkspace.shared.open(URL(string: "https://monkeytype.com/account-settings?tab=apeKeys")!)
            } label: {
                Label("Open my Ape Keys", systemImage: "safari")
            }

            HStack {
                SecureField("ApeKey", text: $keyInput)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(saveKey)
                Button("Paste", action: pasteKey)
                    .help("Paste the key from the clipboard")
            }
            HStack {
                Button("Save", action: saveKey)
                    .keyboardShortcut(.defaultAction)
                    .disabled(keyInput.isEmpty)
                Spacer()
                if store.hasKey {
                    Button("Sign out", role: .destructive, action: signOut)
                }
            }
        }
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 12) {
            statsGrid
            if store.hasKey, !store.history.isEmpty {
                ProgressChart(results: store.chartResults, mode: store.mode, tint: store.accent.color)
            }
            if let activity = store.activity {
                ActivityGraph(activity: activity, tint: store.accent.color)
            }
        }
    }

    private var statsGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            if store.mode.lengths.isEmpty {
                row("Best \(store.mode.rawValue)", store.menuBest.map(fmtBest))
            } else {
                ForEach(store.mode.lengths, id: \.self) { length in
                    row("Best \(store.mode.label(for: length))", store.bests[length].map(fmtBest))
                }
            }
            row("Last test", store.last.map { "\(fmt($0.wpm)) wpm (\(testLabel($0)))" })
            row("Streak", store.streak.map { "\($0.length) d (max \($0.maxLength))" })
            row("Tests", store.typingStats?.completedTests.map { "\($0.formatted()) completed" })
            row("Time typing", store.typingStats?.timeTyping.map(fmtDuration))
            if let date = store.lastUpdate {
                row("Updated", date.formatted(date: .omitted, time: .shortened))
            }
        }
        .font(.callout)
    }

    private var settingsForm: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            Text("Settings").font(.subheadline.weight(.semibold))
            // Le sélecteur segmenté est large : sur sa propre ligne, il ne pousse pas la grille
            // au-delà des 280 pt du panneau (sinon tout le contenu est décalé vers la gauche)
            Text("Theme").font(.callout).foregroundStyle(.secondary)
            Picker("Theme", selection: $store.appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Accent").foregroundStyle(.secondary)
                    Picker("Accent", selection: $store.accent) {
                        ForEach(AccentTheme.allCases) { Text($0.title).tag($0) }
                    }
                }
                GridRow {
                    Text("Mode").foregroundStyle(.secondary)
                    Picker("Mode", selection: $store.mode) {
                        ForEach(TestMode.allCases) { Text($0.title).tag($0) }
                    }
                }
                if !store.mode.lengths.isEmpty {
                    GridRow {
                        Text("Bar record").foregroundStyle(.secondary)
                        Picker("Bar record", selection: $store.menuLength) {
                            ForEach(store.mode.lengths, id: \.self) { length in
                                Text(store.mode.label(for: length)).tag(String?.some(length))
                            }
                        }
                    }
                }
            }
            .labelsHidden()
            .font(.callout)

            Text("Show in menu bar").font(.callout).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    menuItemToggle(.streak)
                    menuItemToggle(.best)
                }
                GridRow {
                    menuItemToggle(.tests)
                    menuItemToggle(.time)
                }
            }
            .font(.callout)

            Button("Done") { showingSettings = false }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Spacer()
                Button {
                    NSWorkspace.shared.open(URL(string: "https://paypal.me/julesWIN10")!)
                } label: {
                    Label("Support me", systemImage: "heart.fill")
                }
                .buttonStyle(.borderless)
                .help("Support TypeBar on PayPal")
            }
            HStack {
                Button("Open Monkeytype") {
                    NSWorkspace.shared.open(URL(string: "https://monkeytype.com")!)
                }
                Spacer()
                Button(editingKey ? "Cancel" : "Key") { editingKey.toggle() }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .font(.caption)
    }

    // MARK: - Helpers

    private func row(_ title: String, _ value: String?) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(value ?? "—").monospacedDigit()
        }
    }

    /// « 60 s », « 25 words », ou juste le mode pour quote/zen/custom
    /// (pour quote, mode2 est l'id de la citation : trop long et sans intérêt ici).
    private func testLabel(_ result: LastResult) -> String {
        guard let mode = TestMode(rawValue: result.mode), !mode.lengths.isEmpty else { return result.mode }
        return mode.label(for: result.mode2)
    }

    private func menuItemToggle(_ item: MenuBarItem) -> some View {
        Toggle(isOn: Binding(
            get: { store.menuItems.contains(item) },
            set: { on in
                if on { store.menuItems.insert(item) } else { store.menuItems.remove(item) }
            }
        )) {
            if item == .best {
                // Le record s'affiche à côté du logo dans la barre : même icône ici
                HStack(spacing: 4) {
                    Image("MenuBarIcon").resizable().frame(width: 13, height: 13)
                    Text(item.title)
                }
            } else {
                Text(item.title)
            }
        }
        .toggleStyle(.checkbox)
    }

    private func fmtDuration(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private func fmtBest(_ pb: PersonalBest) -> String {
        "\(fmt(pb.wpm)) wpm · \(fmt(pb.acc, 1)) %"
    }

    private func fmt(_ value: Double, _ decimals: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)))
    }

    private func saveKey() {
        store.setKey(keyInput)
        keyInput = ""
        editingKey = false
    }

    private func pasteKey() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        keyInput = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func signOut() {
        store.signOut()
        keyInput = ""
        editingKey = false
    }
}
