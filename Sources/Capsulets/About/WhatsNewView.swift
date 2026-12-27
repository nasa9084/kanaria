import SwiftUI

/// Introduces the main new features of a version
struct WhatsNewView: View {
    let whatsNew: WhatsNew

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("\(AppName.current) \(whatsNew.version)の新機能")
                        .font(.lineSeed(.title, bold: true))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("whats-new-title")
                        .padding(.bottom, 4)
                    ForEach(Array(whatsNew.features.enumerated()), id: \.offset) { _, feature in
                        HStack(alignment: .top, spacing: 16) {
                            Image(systemName: feature.symbol)
                                .font(.title)
                                .foregroundStyle(.tint)
                                .frame(minWidth: 40)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(feature.title)
                                    .font(.lineSeed(.headline))
                                Text(feature.detail)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    NavigationLink("すべての変更を見る") {
                        ChangelogView()
                    }
                    .accessibilityIdentifier("whats-new-changelog")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    dismiss()
                } label: {
                    Text("続ける")
                        .font(.lineSeed(.headline))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("whats-new-continue")
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(.background)
            }
        }
    }
}

/// Shows the introduction over the app's first screen, once after an update
struct WhatsNewSheet: ViewModifier {
    @State private var shown: WhatsNew?

    private static var currentVersion: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard shown == nil, let current = Self.currentVersion else { return }
                shown = WhatsNew.unseen(
                    seen: UserDefaults.standard.string(forKey: WhatsNew.seenVersionKey),
                    current: current,
                    isKeyboardAdded: KeyboardInstallation.isListed
                )
                // Otherwise only once it is closed, so that it comes back if the app was quit under it
                if shown == nil { WhatsNew.markSeen(current: current) }
            }
            .sheet(item: $shown, onDismiss: {
                if let current = Self.currentVersion { WhatsNew.markSeen(current: current) }
            }, content: {
                WhatsNewView(whatsNew: $0)
            })
    }
}
