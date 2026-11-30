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
            Text(store.menuTitle)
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
            row("Last test", store.last.map { "\(fmt($0.wpm)) wpm (\($0.mode) \($0.mode2))" })
            row("Streak", store.streak.map { "\($0.length) d (max \($0.maxLength))" })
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
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Theme").foregroundStyle(.secondary)
                    Picker("Theme", selection: $store.appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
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
                        Text("Menu bar").foregroundStyle(.secondary)
                        Picker("Menu bar", selection: $store.menuLength) {
                            ForEach(store.mode.lengths, id: \.self) { length in
                                Text(store.mode.label(for: length)).tag(String?.some(length))
                            }
                        }
                    }
                }
            }
            .labelsHidden()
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
