import SwiftUI
import AppKit
import CuitCore

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var selection: Section = .idle

    enum Section: String, CaseIterable, Identifiable {
        case general = "General"
        case idle = "Idle Management"
        case countdown = "Count Down"
        case about = "About"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .idle: return "clock.arrow.circlepath"
            case .countdown: return "timer"
            case .about: return "info.circle"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.icon)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 220)
        } detail: {
            Group {
                switch selection {
                case .general: GeneralPane()
                case .idle: IdlePane()
                case .countdown: CountdownPane()
                case .about: AboutPane()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct GeneralPane: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(
                    get: { store.settings.launchAtLogin },
                    set: { store.settings.launchAtLogin = $0; store.save() }
                ))
            }
            Section("Daily Reset") {
                Toggle("Quit unwhitelisted apps every day", isOn: Binding(
                    get: { store.settings.dailyResetEnabled },
                    set: { store.settings.dailyResetEnabled = $0; store.save() }
                ))
                if store.settings.dailyResetEnabled {
                    Stepper(
                        value: Binding(
                            get: { store.settings.dailyResetHour },
                            set: { store.settings.dailyResetHour = $0; store.save() }
                        ),
                        in: 0...23
                    ) {
                        Text("Reset at \(String(format: "%02d:00", store.settings.dailyResetHour))")
                    }
                }
            }
            Section("Close to Quit") {
                Toggle("Quit apps when their last window closes", isOn: Binding(
                    get: { store.settings.closeToQuitEnabled },
                    set: { store.settings.closeToQuitEnabled = $0; store.save() }
                ))
            }
        }
        .formStyle(.grouped)
    }
}

private struct IdlePane: View {
    @EnvironmentObject var store: AppStore
    @State private var showingPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Idle Action").font(.headline)
                Spacer()
            }
            GroupBox {
                VStack(spacing: 12) {
                    HStack {
                        Text("Enable")
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { store.settings.idleEnabled },
                            set: { store.settings.idleEnabled = $0; store.save() }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                    }
                    Divider()
                    HStack {
                        Image(systemName: "clock")
                        Text("When idle for:")
                        Spacer()
                        TextField("", value: Binding(
                            get: { store.settings.idleMinutes },
                            set: { store.settings.idleMinutes = max(1, $0); store.save() }
                        ), format: .number)
                        .frame(width: 60)
                        .textFieldStyle(.roundedBorder)
                        Text("min")
                            .foregroundStyle(.secondary)
                        Picker("", selection: Binding(
                            get: { store.settings.idleAction },
                            set: { store.settings.idleAction = $0; store.save() }
                        )) {
                            Text("Quit").tag(QuitAction.quit)
                            Text("Hide").tag(QuitAction.hide)
                        }
                        .labelsHidden()
                        .frame(width: 90)
                    }
                }
                .padding(8)
            }
            HStack {
                Text("Whitelist - Exempted Applications").font(.headline)
                Spacer()
                Button {
                    showingPicker = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
            Text("The system application has been excluded by default.")
                .font(.caption)
                .foregroundStyle(.secondary)
            WhitelistList()
        }
        .sheet(isPresented: $showingPicker) {
            AppPickerSheet { bundleID in
                store.settings.whitelist.insert(bundleID)
                store.save()
            }
        }
    }
}

private struct WhitelistList: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(Array(store.settings.whitelist).sorted(), id: \.self) { bid in
                    HStack(spacing: 10) {
                        AppIconView(bundleID: bid).frame(width: 22, height: 22)
                        Text(appName(for: bid))
                        Spacer()
                        Button {
                            store.settings.whitelist.remove(bid)
                            store.save()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func appName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleID
    }
}

private struct CountdownPane: View {
    @EnvironmentObject var store: AppStore
    @State private var showingPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Managed Applications").font(.headline)
                Spacer()
                Button {
                    showingPicker = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(store.settings.countdownRules) { rule in
                        CountdownRow(rule: rule)
                    }
                    if store.settings.countdownRules.isEmpty {
                        Text("Add an app to start a countdown.")
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 30)
                    }
                }
            }
        }
        .sheet(isPresented: $showingPicker) {
            AppPickerSheet { bundleID in
                let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?
                    .deletingPathExtension().lastPathComponent ?? bundleID
                let rule = CountdownRule(bundleID: bundleID, displayName: name, minutes: 30)
                if !store.settings.countdownRules.contains(where: { $0.bundleID == bundleID }) {
                    store.settings.countdownRules.append(rule)
                    store.save()
                }
            }
        }
    }
}

private struct CountdownRow: View {
    @EnvironmentObject var store: AppStore
    let rule: CountdownRule

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(bundleID: rule.bundleID).frame(width: 22, height: 22)
            Text(rule.displayName).frame(width: 110, alignment: .leading)
            Spacer()
            Image(systemName: "clock")
                .foregroundStyle(.secondary)
            TextField("", value: Binding(
                get: { rule.minutes },
                set: { newValue in
                    if let idx = store.settings.countdownRules.firstIndex(where: { $0.bundleID == rule.bundleID }) {
                        store.settings.countdownRules[idx].minutes = max(1, newValue)
                        store.save()
                    }
                }
            ), format: .number)
            .frame(width: 56)
            .textFieldStyle(.roundedBorder)
            Text("min").foregroundStyle(.secondary)
            Picker("", selection: Binding(
                get: { rule.action },
                set: { newValue in
                    if let idx = store.settings.countdownRules.firstIndex(where: { $0.bundleID == rule.bundleID }) {
                        store.settings.countdownRules[idx].action = newValue
                        store.save()
                    }
                }
            )) {
                Text("Quit").tag(QuitAction.quit)
                Text("Hide").tag(QuitAction.hide)
            }
            .labelsHidden()
            .frame(width: 90)

            Button {
                if rule.enabled {
                    store.stopCountdown(bundleID: rule.bundleID)
                } else {
                    store.startCountdown(bundleID: rule.bundleID)
                }
            } label: {
                Image(systemName: rule.enabled ? "stop.circle.fill" : "play.circle.fill")
                    .foregroundStyle(rule.enabled ? .red : Color.accentColor)
            }
            .buttonStyle(.plain)

            if let remaining = store.remainingCountdown(rule) {
                Text(format(seconds: remaining))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Button {
                store.settings.countdownRules.removeAll { $0.bundleID == rule.bundleID }
                store.save()
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func format(seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

private struct AboutPane: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "circle.dotted")
                    .font(.system(size: 48))
                    .foregroundStyle(Color(red: 0.55, green: 0.30, blue: 1.0))
                VStack(alignment: .leading, spacing: 4) {
                    Text("cuit").font(.title2).bold()
                    Text("Close Unused Idle Tasks")
                        .foregroundStyle(.secondary)
                    Text("v\(Bundle.main.shortVersion ?? "0.1.0")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Divider()
            Text("Take control of your Mac with intelligent app quitting. cuit automatically quits selected or idle apps to keep your Mac clean, fast, and distraction-free.")
                .font(.callout)
                .foregroundStyle(.secondary)
            updatesBlock
            HStack(spacing: 12) {
                Link("GitHub", destination: URL(string: "https://github.com/sliday/cuit")!)
                Link("Website", destination: URL(string: "https://cuit.app")!)
                Link("Report Issue", destination: URL(string: "https://github.com/sliday/cuit/issues")!)
            }
            Spacer()
            Text("Free for personal use. MIT licensed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var updatesBlock: some View {
        GroupBox {
            HStack(spacing: 12) {
                Image(systemName: store.updateAvailable != nil ? "sparkles" : "checkmark.seal")
                    .foregroundStyle(store.updateAvailable != nil
                                     ? Color(red: 0.69, green: 0.42, blue: 1.0)
                                     : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    if let result = store.updateAvailable {
                        Text("Update \(result.latest.tag) available").font(.callout).bold()
                        Text("You are on v\(Bundle.main.shortVersion ?? "0.1.0").")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("cuit is up to date.").font(.callout)
                        Text(lastCheckedString).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if store.isCheckingForUpdates {
                    ProgressView().controlSize(.small)
                } else if let result = store.updateAvailable {
                    Button("Download…") { NSWorkspace.shared.open(result.latest.htmlURL) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Check Now") {
                        if let delegate = NSApp.delegate as? AppDelegate {
                            Task { await delegate.checkForUpdates() }
                        }
                    }
                }
            }
            .padding(8)
        }
    }

    private var lastCheckedString: String {
        guard let when = store.lastUpdateCheck else { return "Never checked yet." }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last checked \(formatter.localizedString(for: when, relativeTo: Date()))."
    }
}

private struct AppPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var apps: [RunningApp] = []
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick an Application").font(.headline)
            TextField("Search…", text: $query)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(filtered, id: \.bundleID) { app in
                        Button {
                            onPick(app.bundleID)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                AppIconView(bundleID: app.bundleID).frame(width: 22, height: 22)
                                Text(app.name)
                                Spacer()
                                Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(minHeight: 280)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 420)
        .onAppear(perform: load)
    }

    private func load() {
        apps = WorkspaceAppLister().list().sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    private var filtered: [RunningApp] {
        guard !query.isEmpty else { return apps }
        return apps.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.bundleID.localizedCaseInsensitiveContains(query)
        }
    }
}
