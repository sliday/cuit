import SwiftUI
import AppKit
import CuitCore

struct MenuBarView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var appDelegate: AppDelegate

    private static let cuitBundleID = "app.cuit"
    private static let maxRows = 10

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
                    topIdleSection
                    if !activeCountdowns.isEmpty {
                        countdownSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            Divider()
            footer
        }
        .frame(width: 380)
        .background(.ultraThinMaterial)
    }

    private var rankedIdleApps: [(RunningApp, TimeInterval)] {
        store.runningApps.compactMap { app -> (RunningApp, TimeInterval)? in
            guard app.bundleID != Self.cuitBundleID else { return nil }
            guard app.bundleID != store.foregroundBundleID else { return nil }
            guard !store.settings.whitelist.contains(app.bundleID) else { return nil }
            let idle = store.idleSeconds[app.bundleID] ?? 0
            return (app, idle)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(Self.maxRows)
        .map { $0 }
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

    private var topIdleSection: some View {
        let apps = rankedIdleApps
        let threshold = TimeInterval(store.settings.idleMinutes * 60)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle("Top Idle Apps")
                Spacer()
                if !apps.isEmpty {
                    Text("\(apps.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.18))
                        .clipShape(Capsule())
                }
            }
            if apps.isEmpty {
                emptyState
            } else {
                ForEach(apps, id: \.0.bundleID) { (app, idle) in
                    idleRow(app: app, idle: idle, threshold: threshold)
                }
            }
        }
    }

    private func idleRow(app: RunningApp, idle: TimeInterval, threshold: TimeInterval) -> some View {
        let progress = threshold > 0 ? min(1.0, idle / threshold) : 0
        return HStack(spacing: 10) {
            AppIconView(bundleID: app.bundleID)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color(red: 0.69, green: 0.42, blue: 1.0))
                    .frame(height: 3)
            }
            Spacer(minLength: 4)
            Text(formatIdle(idle))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
            Button {
                store.quit(bundleID: app.bundleID)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.red.opacity(0.75))
            }
            .buttonStyle(.plain)
            .help("Quit \(app.name)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var countdownSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Active Countdowns")
            ForEach(activeCountdowns) { rule in
                HStack(spacing: 10) {
                    AppIconView(bundleID: rule.bundleID)
                        .frame(width: 18, height: 18)
                    Text(rule.displayName)
                        .font(.system(size: 12))
                        .lineLimit(1)
                    Spacer()
                    if let remaining = store.remainingCountdown(rule) {
                        Text(formatIdle(remaining))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color(red: 0.69, green: 0.42, blue: 1.0))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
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
        if s >= 3600 {
            return String(format: "%dh %02dm", s / 3600, (s % 3600) / 60)
        }
        return String(format: "%dm %02ds", s / 60, s % 60)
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
