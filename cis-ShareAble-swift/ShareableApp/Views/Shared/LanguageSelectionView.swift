import SwiftUI

/// Shown once, the first time someone logs in on this device, and reused
/// from Settings › Language to change it later.
struct LanguageSelectionView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss

    /// True for the first-login screen (full-screen, "Continue" button);
    /// false when pushed from Settings (selection applies immediately).
    var isOnboarding = false

    @State private var selection: AppLanguage = LanguageManager.shared.language

    var body: some View {
        if isOnboarding {
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "globe")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.brandGreen)
                // Shown in both languages, since we don't know which the
                // person reads yet.
                VStack(spacing: 4) {
                    Text(verbatim: "Choose your language")
                        .font(.title2.bold())
                    Text(verbatim: "選擇您的語言")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                languageOptions
                    .padding(.horizontal)
                Spacer()
                Button {
                    languageManager.select(selection)
                } label: {
                    Text(verbatim: selection == .traditionalChinese ? "繼續" : "Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                Text("You can change this later in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .environment(\.locale, selection.locale)
                    .padding(.bottom)
            }
            .background(Color.brandBackground.ignoresSafeArea())
        } else {
            Form {
                Section {
                    languageOptions
                }
            }
            .navigationTitle("Language")
        }
    }

    private var languageOptions: some View {
        VStack(spacing: 10) {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    selection = language
                    if !isOnboarding { languageManager.select(language) }
                } label: {
                    HStack {
                        Text(verbatim: language.nativeName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        if selection == language {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.brandGreen)
                        } else {
                            Image(systemName: "circle")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, isOnboarding ? 14 : 4)
                    .padding(.horizontal, isOnboarding ? 16 : 0)
                    .background {
                        if isOnboarding {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemBackground))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == language ? .isSelected : [])
            }
        }
    }
}
