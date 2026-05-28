import SwiftUI
import AppKit
import CuitCore

struct MenuBarView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var appDelegate: AppDelegate

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let update = store.updateAvailable {
                updateBanner(update)
                Divider()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if store.settings.idleEnabled {
                        autoQuitSection
                    }
                    if !store.settings.countdownRules.filter({ $0.enabled }).isEmpty {
                        countdownSection
                    }
                    if !anyActive {
                        emptyState
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            Divider()
            footer
        }
        .frame(width: 340)
        .background(.ultraThinMaterial)
    }

    private var anyActive: Bool {
        !idleApps.isEmpty || !activeCountdowns.isEmpty
    }

    private var idleApps: [(RunningApp, TimeInterval)] {
        let threshold = TimeInterval(store.settings.idleMinutes * 60) * 0.5
        return store.runningApps.compactMap { app in
            guard !store.settings.whitelist.contains(app.bundleID) else { return nil }
            guard app.bundleID != store.foregroundBundleID else { return nil }
            let idle = store.idleSeconds[app.bundleID] ?? 0
            guard idle >= threshold else { return nil }
            return (app, idle)
        }.sorted { $0.1 > $1.1 }
    }

    private var activeCountdowns: [CountdownRule] {
        store.settings.countdownRules.filter { $0.enabled && $0.startedAt != nil }
    }

    private var header: some View {
        HStack {
            Image(systemName: "circle.dotted")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(LinearGradient(
                    colors: [Color(red: 0.48, green: 0.17, blue: 1.0),
                             Color(red: 0.69, green: 0.42, blue: 1.0)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            Text("cuit")
                .font(.system(size: 14, weight: .semibold))
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.settings.idleEnabled },
                set: { newValue in
                    store.settings.idleEnabled = newValue
                    store.save()
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var autoQuitSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Auto-Quit Idle Apps")
            if idleApps.isEmpty {
                Text("Nothing close to idle yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(idleApps, id: \.0.bundleID) { (app, idle) in
                    HStack(spacing: 8) {
                        AppIconView(bundleID: app.bundleID)
                            .frame(width: 18, height: 18)
                        Text(app.name)
                            .font(.system(size: 12))
                            .lineLimit(1)
                        Spacer()
                        Text(formatIdle(idle))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var countdownSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Countdown Apps")
            ForEach(activeCountdowns) { rule in
                HStack(spacing: 8) {
                    AppIconView(bundleID: rule.bundleID)
                        .frame(width: 18, height: 18)
                    Text(rule.displayName)
                        .font(.system(size: 12))
                        .lineLimit(1)
                    Spacer()
                    if let remaining = store.remainingCountdown(rule) {
                        Text(formatIdle(remaining))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color(red: 0.69, green: 0.42, blue: 1.0))
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "moon.zzz")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("Your Mac is calm.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
    }

    private func updateBanner(_ result: UpdateResult) -> some View {
        Button {
            NSWorkspace.shared.open(result.latest.htmlURL)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text("Update \(result.latest.tag) available")
                    .font(.system(size: 11, weight: .medium))
                Spacer()
                Text("Open")
                    .font(.system(size: 11, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(red: 0.48, green: 0.17, blue: 1.0).opacity(0.18))
            .foregroundStyle(Color(red: 0.78, green: 0.55, blue: 1.0))
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack {
            Button("Settings…") {
                appDelegate.openSettingsWindow()
            }
            .keyboardShortcut(",", modifiers: [.command])
            .buttonStyle(.plain)
            .font(.system(size: 12))

            Spacer()

            Button("Quit cuit") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: [.command])
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func formatIdle(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        let m = s / 60
        let r = s % 60
        return String(format: "%dm %02ds", m, r)
    }
}

struct AppIconView: NSViewRepresentable {
    let bundleID: String

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        return view
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {
        if let path = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path {
            nsView.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            nsView.image = NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        }
    }
}
