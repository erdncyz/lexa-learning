import SwiftUI
import AuthenticationServices

/// Giriş / kayıt / şifre sıfırlama akışı.
struct AuthFlowView: View {
    @State private var viewModel: AuthViewModel
    @State private var path: [AuthScreen] = []
    let initial: AuthScreen
    let onClose: () -> Void

    init(app: AppState, initial: AuthScreen, onClose: @escaping () -> Void) {
        self.initial = initial
        self.onClose = onClose
        _viewModel = State(initialValue: AuthViewModel(app: app, onSuccess: onClose))
    }

    var body: some View {
        NavigationStack(path: $path) {
            AuthFormView(screen: initial, viewModel: viewModel, onBack: onClose, navigate: navigate)
                .navigationDestination(for: AuthScreen.self) { screen in
                    AuthFormView(screen: screen, viewModel: viewModel, onBack: { path.removeLast() }, navigate: navigate)
                }
        }
    }

    private func navigate(_ screen: AuthScreen) {
        viewModel.resetMessages()
        if screen == initial {
            path.removeAll()
        } else if path.last != screen {
            path.append(screen)
        }
    }
}

private struct AuthFormView: View {
    let screen: AuthScreen
    @Bindable var viewModel: AuthViewModel
    let onBack: () -> Void
    let navigate: (AuthScreen) -> Void
    @FocusState private var focus: AuthViewModel.Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                CircleIconButton(symbol: "chevron.left", label: L10n.text("Geri"), action: onBack)

                Image("LexaLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 92, height: 92)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(LexaFont.ui(30, weight: .bold)).foregroundStyle(LexaColor.ink)
                    Text(lead).font(LexaFont.ui(16)).foregroundStyle(LexaColor.ink2)
                }

                fields

                if let message = viewModel.errorMessage {
                    Label(message, systemImage: "exclamationmark.circle")
                        .font(LexaFont.ui(14, weight: .medium))
                        .foregroundStyle(LexaColor.dangerInk)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                if let info = viewModel.infoMessage {
                    Label(info, systemImage: "envelope")
                        .font(LexaFont.ui(14, weight: .medium))
                        .foregroundStyle(LexaColor.accent)
                }

                Button {
                    Task { await viewModel.submit(screen) }
                } label: {
                    if viewModel.isLoading { ProgressView().tint(LexaColor.onAccent) } else { Text(submitTitle) }
                }
                .buttonStyle(.lexaPrimary)
                .disabled(!viewModel.canSubmit(screen))

                if screen != .reset {
                    orDivider
                    AppleSignInButton(isDisabled: viewModel.isLoading) { result, nonce in
                        Task { await viewModel.signInWithApple(result, nonce: nonce) }
                    }
                    GoogleButton(isDisabled: viewModel.isLoading) {
                        Task { await viewModel.signInWithGoogle() }
                    }
                }

                switchLine
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PastelBackground())
        .toolbar(.hidden, for: .navigationBar)
        .onSubmit(advanceFocus)
    }

    private var title: String {
        switch screen {
        case .login: L10n.text("Tekrar hoş geldin")
        case .signup(let keep): keep ? L10n.text("Öğrendiklerini kaybetme") : L10n.text("LEXA'ya katıl")
        case .reset: L10n.text("Şifreni sıfırla")
        }
    }

    private var lead: String {
        switch screen {
        case .login: L10n.text("Kaldığın yerden öğrenmeye devam et.")
        case .signup(let keep): keep ? L10n.text("Hesap oluşturarak öğrenme ilerlemeni koru.") : L10n.text("Kelimelerle öğrenme yolculuğuna başla.")
        case .reset: L10n.text("Hesabının e-posta adresini yaz.")
        }
    }

    private var submitTitle: String {
        switch screen {
        case .login: L10n.text("Giriş Yap")
        case .signup: L10n.text("Hesap Oluştur")
        case .reset: L10n.text("Sıfırlama Bağlantısı Gönder")
        }
    }

    @ViewBuilder
    private var fields: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.m) {
            if case .signup = screen {
                AuthTextField(label: L10n.text("Ad Soyad"), text: $viewModel.name, error: viewModel.error(for: .name, screen: screen),
                              content: .name, focus: $focus, field: .name) { viewModel.touched.insert(.name) }
            }
            AuthTextField(label: L10n.text("E-posta adresi"), text: $viewModel.email, error: viewModel.error(for: .email, screen: screen),
                          content: .emailAddress, keyboard: .emailAddress, focus: $focus, field: .email) { viewModel.touched.insert(.email) }
            if screen != .reset {
                AuthTextField(label: L10n.text("Şifre"), text: $viewModel.password, error: viewModel.error(for: .password, screen: screen),
                              content: screen == .login ? .password : .newPassword, secure: true, focus: $focus, field: .password) { viewModel.touched.insert(.password) }
            }
            if case .signup = screen {
                AuthTextField(label: L10n.text("Şifre tekrar"), text: $viewModel.password2, error: viewModel.error(for: .password2, screen: screen),
                              content: .newPassword, secure: true, focus: $focus, field: .password2) { viewModel.touched.insert(.password2) }
            }
            if screen == .login {
                Button(L10n.text("Şifremi Unuttum")) { navigate(.reset) }
                    .font(LexaFont.ui(15, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var orDivider: some View {
        HStack(spacing: LexaSpacing.s) {
            Rectangle().fill(LexaColor.line.opacity(0.6)).frame(height: 1)
            Text(L10n.text("veya")).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
            Rectangle().fill(LexaColor.line.opacity(0.6)).frame(height: 1)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var switchLine: some View {
        switch screen {
        case .login:
            HStack(spacing: 4) {
                Text(L10n.text("Hesabın yok mu?")).foregroundStyle(LexaColor.ink2)
                Button(L10n.text("Hesap Oluştur")) { navigate(.signup(keepProgress: false)) }.fontWeight(.semibold).foregroundStyle(LexaColor.accent)
            }
            .font(LexaFont.ui(15))
            .frame(maxWidth: .infinity)
        case .signup:
            HStack(spacing: 4) {
                Text(L10n.text("Zaten hesabın var mı?")).foregroundStyle(LexaColor.ink2)
                Button(L10n.text("Giriş Yap")) { navigate(.login) }.fontWeight(.semibold).foregroundStyle(LexaColor.accent)
            }
            .font(LexaFont.ui(15))
            .frame(maxWidth: .infinity)
        case .reset:
            EmptyView()
        }
    }

    private func advanceFocus() {
        switch focus {
        case .name: focus = .email
        case .email: focus = screen == .reset ? nil : .password
        case .password: if case .signup = screen { focus = .password2 } else { focus = nil }
        default: focus = nil
        }
        if focus == nil { Task { await viewModel.submit(screen) } }
    }
}

struct AuthTextField: View {
    let label: String
    @Binding var text: String
    let error: String?
    var content: UITextContentType?
    var keyboard: UIKeyboardType = .default
    var secure = false
    var focus: FocusState<AuthViewModel.Field?>.Binding
    let field: AuthViewModel.Field
    let onCommit: () -> Void

    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(LexaFont.ui(15, weight: .semibold)).foregroundStyle(LexaColor.ink)
            HStack {
                Group {
                    if secure && !reveal {
                        SecureField("", text: $text)
                    } else {
                        TextField("", text: $text)
                    }
                }
                .font(LexaFont.ui(16))
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(field == .name ? .words : .never)
                .autocorrectionDisabled()
                .focused(focus, equals: field)
                .submitLabel(.next)
                .accessibilityLabel(label)

                if secure {
                    Button { reveal.toggle() } label: {
                        Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(LexaColor.ink2)
                    }
                    .accessibilityLabel(reveal ? L10n.text("Şifreyi gizle") : L10n.text("Şifreyi göster"))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LexaColor.glass.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(error == nil ? LexaColor.glass.opacity(0.9) : LexaColor.danger, lineWidth: error == nil ? 1 : 1.5))
            .onChange(of: focus.wrappedValue) { old, new in
                if old == field && new != field { onCommit() }
            }

            if let error {
                Text(error).font(LexaFont.ui(13)).foregroundStyle(LexaColor.dangerInk)
            }
        }
    }
}

/// Apple / Google butonları için ortak stil: uygulamanın ikincil butonuyla aynı cam kapsül.
struct SocialButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LexaFont.ui(16, weight: .semibold))
            .foregroundStyle(LexaColor.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(LexaColor.glass.opacity(configuration.isPressed ? 0.8 : 0.55)))
            .overlay(Capsule().strokeBorder(LexaColor.glass.opacity(0.9)))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.55)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(LexaMotion.fast, value: configuration.isPressed)
    }
}

/// "Apple ile devam et" — uygulama tasarımında; her istekte yeni nonce üretir.
struct AppleSignInButton: View {
    var title = L10n.text("Apple ile devam et")
    var isDisabled = false
    let onCompletion: (Result<ASAuthorization, Error>, AppleNonce) -> Void

    var body: some View {
        Button {
            Task {
                let nonce = AppleNonce()
                do {
                    let authorization = try await AppleSignInFlow.run(nonce: nonce)
                    onCompletion(.success(authorization), nonce)
                } catch {
                    onCompletion(.failure(error), nonce)
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "apple.logo").font(.system(size: 19, weight: .medium))
                Text(title)
            }
        }
        .buttonStyle(SocialButtonStyle())
        .disabled(isDisabled)
    }
}

/// "Google ile devam et" — uygulama tasarımında, resmi renkli G logosuyla.
struct GoogleButton: View {
    var title = L10n.text("Google ile devam et")
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image("GoogleG").resizable().scaledToFit().frame(width: 19, height: 19)
                Text(title)
            }
        }
        .buttonStyle(SocialButtonStyle())
        .disabled(isDisabled)
    }
}

/// Apple giriş penceresini kodla açar (özel tasarımlı buton için).
@MainActor
private final class AppleSignInFlow: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<ASAuthorization, Error>?
    /// Controller kendini tutmaz; istek bitene kadar burada yaşar.
    private var controller: ASAuthorizationController?
    private static var current: AppleSignInFlow?

    static func run(nonce: AppleNonce) async throws -> ASAuthorization {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = nonce.sha256
        let flow = AppleSignInFlow()
        current = flow
        defer { current = nil }
        return try await withCheckedThrowingContinuation { continuation in
            flow.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            flow.controller = controller
            controller.delegate = flow
            controller.presentationContextProvider = flow
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated {
            continuation?.resume(returning: authorization)
            continuation = nil
            self.controller = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated {
            continuation?.resume(throwing: error)
            continuation = nil
            self.controller = nil
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { Self.windowAnchor() }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated { Self.windowAnchor() }
        }
    }

    /// iPad incelemesinde anahtar pencere yoksa boş bir anchor Apple girişini hata ile kapatır.
    private static func windowAnchor() -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        if let window = scene?.keyWindow ?? scene?.windows.first(where: { !$0.isHidden }) ?? scene?.windows.first {
            return window
        }
        guard let scene else { return ASPresentationAnchor() }
        let window = UIWindow(windowScene: scene)
        window.makeKeyAndVisible()
        return window
    }
}
