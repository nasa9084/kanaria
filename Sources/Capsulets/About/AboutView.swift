import SwiftUI
import UIKit

/// General information about the app: logo, name, version, copyright, what changed in each version, and links to the privacy policy, the feedback form and licenses.
/// Opened from the (i) button on the keyboard screen
struct AboutView: View {
    static let privacyPolicyURL = URL(string: "https://privacy.web-apps.tech/#kanaria")!
    static let copyright = "© 2026 nasa9084"

    @Environment(\.dismiss) private var dismiss
    @State private var tipsSent = TipSection.initialSentCount

    /// "1.0 (108)": the version and the build number
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        logo
                        Text(AppName.current)
                            .font(.lineSeed(.largeTitle, bold: true))
                            .accessibilityIdentifier("about-title")
                        VStack(spacing: 4) {
                            Text("バージョン \(Self.versionText)")
                                .accessibilityIdentifier("about-version")
                            Text(Self.copyright)
                        }
                        .font(.lineSeed(.footnote))
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
                Section {
                    NavigationLink("更新履歴") {
                        ChangelogView()
                    }
                    .accessibilityIdentifier("about-changelog")
                    Link(destination: Self.privacyPolicyURL) {
                        HStack {
                            Text("プライバシーポリシー")
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("about-privacy-policy")
                    CommerceDisclosureLink()
                    Link(destination: FeedbackLink.url) {
                        HStack {
                            Text("ご意見・不具合を送る")
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("about-feedback")
                    NavigationLink("オープンソースライセンス") {
                        OpenSourceLicenseListView()
                    }
                    .accessibilityIdentifier("about-licenses")
                }
                TipSection(sentCount: $tipsSent)
            }
            .scrollsToTipThanks(sentCount: tipsSent)
            .navigationTitle("このアプリについて")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                        .accessibilityIdentifier("about-close")
                }
            }
        }
    }

    /// The app icon (a copy in the asset catalog, because the app icon itself cannot be loaded as an image).
    /// The test host has no asset catalog, so it shows a symbol instead
    @ViewBuilder
    private var logo: some View {
        if let image = UIImage(named: "AboutLogo") {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                .accessibilityHidden(true)
        } else {
            Image(systemName: "keyboard")
                .font(.system(size: 64))
                .frame(width: 120, height: 120)
                .accessibilityHidden(true)
        }
    }
}

/// The third-party components included in the app
struct OpenSourceLicenseListView: View {
    var body: some View {
        List(OpenSourceLicenses.components) { component in
            NavigationLink {
                OpenSourceLicenseView(component: component)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(component.name)
                    Text(component.licenseName)
                        .font(.lineSeed(.caption))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("license-\(component.name)")
        }
        .navigationTitle("オープンソースライセンス")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One component: what it is used for, where it comes from, and the full license text
struct OpenSourceLicenseView: View {
    let component: OpenSourceComponent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !component.purpose.isEmpty {
                    Text(component.purpose)
                        .foregroundStyle(.secondary)
                }
                if let url = URL(string: component.url) {
                    Link(component.url, destination: url)
                        .font(.lineSeed(.footnote))
                }
                Text(component.licenseText)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("license-text")
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(component.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
