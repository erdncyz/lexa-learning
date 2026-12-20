import SwiftUI

/// Liderlik tablosunda görünen adı sorar ya da düzenler.
struct NameSheet: View {
    let initial: String
    /// Oyuna girerken soruluyorsa "Kaydet ve oyna" yazar.
    var beforeGame = false
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    static let maxLength = 24

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { (2...Self.maxLength).contains(trimmed.count) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(beforeGame ? L10n.text("Oyuna başlamadan önce adın ne?") : L10n.text("Adın"))
                        .font(LexaFont.ui(22, weight: .bold))
                        .foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Liderlik tablosunda bu adla görüneceksin. İstediğin zaman Profil'den değiştirebilirsin."))
                        .font(LexaFont.ui(15))
                        .foregroundStyle(LexaColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField(L10n.text("Adın ya da takma adın"), text: $name)
                    .font(LexaFont.ui(18, weight: .medium))
                    .textContentType(.nickname)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($focused)
                    .padding(.horizontal, 16)
                    .frame(height: 54)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LexaColor.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focused ? LexaColor.accent : LexaColor.line, lineWidth: focused ? 2 : 1))
                    .onChange(of: name) { _, value in
                        if value.count > Self.maxLength { name = String(value.prefix(Self.maxLength)) }
                    }
                    .onSubmit(save)
                Text(L10n.text("%@/%@ karakter", "\(trimmed.count)", "\(Self.maxLength)"))
                    .font(LexaFont.ui(12))
                    .foregroundStyle(LexaColor.ink2)
                Button(beforeGame ? L10n.text("Kaydet ve oyna") : L10n.text("Kaydet"), action: save)
                    .buttonStyle(.lexaPrimary)
                    .disabled(!valid)
                Spacer(minLength: 0)
            }
            .padding(LexaSpacing.gutter)
            .background(LexaColor.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("Vazgeç")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            name = initial
            focused = true
        }
    }

    private func save() {
        guard valid else { return }
        onSave(trimmed)
        dismiss()
    }
}
