import SwiftUI
import AppKit
import BucksleyKit
import BucksleyUI

/// The Mac "support Bucksley" card (Standard Settings, ported from Jotley via Glimmer): after five
/// core actions it returns at most once a week until every action has been opened. "Later" waits a
/// week; "Don't show again" stops it for good.
extension SupportPrompt {
    static func recordCoreAction() { recordCoreAction(in: .standard) }

    struct Presenter: ViewModifier {
        @Environment(\.scenePhase) private var phase
        @State private var showing = false
        @State private var tick = 0

        func body(content: Content) -> some View {
            content
                .task(id: tick) {
                    // Check every few minutes; only show while the app is active and idle with no sheet in front.
                    do { try await Task.sleep(for: .seconds(tick == 0 ? 20 : 240)) } catch { return }
                    if NSApp.isActive, let window = NSApp.keyWindow, !window.isSheet, window.attachedSheet == nil,
                       SupportPrompt.claim() { showing = true }
                    tick += 1
                }
                .sheet(isPresented: $showing) { SupportSheet(isReminder: true) }
        }
    }
}

/// Feedback, share, support and more apps, each ticked once opened.
struct SupportSheet: View {
    let isReminder: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @AppStorage(SupportPrompt.actionsKey) private var clicks = ""
    @State private var sharePicker = SupportSharePicker()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(BucksleyTheme(preference: BucksleyPreferences.store.string(forKey: BucksleyTheme.preferenceKey)).iconName ?? "AppIconImage")
                    .resizable().frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Free software.\nSupported by people.").font(palette.title(20)).accessibilityAddTraits(.isHeader)
                    Text("Help more people discover Bucksley and tell us what we can improve.")
                        .foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 8) {
                row("Send feedback", detail: "Tell us what’s working and what could be better", symbol: "bubble.left.and.bubble.right.fill", tint: palette.color(1), action: .feedback) {
                    visit(.feedback, url: SupportPrompt.Links.feedback)
                }
                row("Share Bucksley", detail: "Send someone a link to the app", symbol: "square.and.arrow.up.fill", tint: palette.accent, action: .share) {
                    sharePicker.show { if SupportPrompt.record(.share), isReminder { dismiss() } }
                }
                .background(SupportShareAnchor(view: sharePicker.anchor).allowsHitTesting(false))
                row("Open a Support Ticket", detail: "Free help from a real person", symbol: "headphones", tint: palette.color(2), action: .support) {
                    visit(.support, url: SupportPrompt.Links.support)
                }
                row("More Free Apps from Project ATOM", detail: "Explore more free apps from Project ATOM", symbol: "square.grid.2x2.fill", tint: palette.color(4), action: .apps) {
                    visit(.apps, url: SupportPrompt.Links.protomotaApps)
                }
            }
            Text("Checkmarks show which buttons you’ve opened.").font(.caption).foregroundStyle(palette.muted)
            HStack {
                if isReminder {
                    Button("Don’t show again") { SupportPrompt.dismissForGood(); dismiss() }
                        .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.muted)
                        .accessibilityIdentifier("support.neverShow")
                }
                Spacer()
                Button(isReminder ? "Later" : "Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("support.later")
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(palette.canvas)
        .accessibilityIdentifier("supportReminder")
    }

    private func visit(_ action: SupportPrompt.Action, url: URL) {
        let finished = SupportPrompt.record(action)
        openURL(url)
        if finished, isReminder { dismiss() }
    }

    private func row(_ title: String, detail: String, symbol: String, tint: Color, action: SupportPrompt.Action, perform: @escaping () -> Void) -> some View {
        let clicked = SupportPrompt.clicked(clicks).contains(action)
        return Button(action: perform) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(tint).frame(width: 30, height: 30).background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.system(size: 11)).foregroundStyle(palette.muted)
                }
                Spacer()
                Image(systemName: clicked ? "checkmark.circle.fill" : "arrow.up.right").foregroundStyle(clicked ? palette.gain : palette.muted)
            }
            .padding(10).background(palette.card, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(clicked ? "Previously opened" : "")
        .accessibilityIdentifier("support.\(action.rawValue)")
    }
}

private struct SupportShareAnchor: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

@MainActor
final class SupportSharePicker: NSObject, NSSharingServicePickerDelegate {
    let anchor = NSView()
    private var picker: NSSharingServicePicker?
    private var finished: (() -> Void)?

    func show(finished: @escaping () -> Void) {
        guard picker == nil, anchor.window != nil else { return }
        let picker = NSSharingServicePicker(items: [SupportPrompt.Links.website])
        self.picker = picker
        self.finished = finished
        picker.delegate = self
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    nonisolated func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        Task { @MainActor in self.complete() }
    }

    private func complete() {
        let completion = finished
        finished = nil
        picker = nil
        completion?()
    }
}
