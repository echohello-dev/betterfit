import AuthenticationServices
import BetterFit
import SwiftUI

/// Sign In View with Apple, Google, Email/Password, and Guest Mode
struct SignInView: View {
    let theme: AppTheme
    // Apple: idToken, nonce, full name (first authorization only), Apple user ID
    let onSignIn: (String, String, PersonNameComponents?, String) async throws -> Void
    let onEmailSignIn: (String, String) async throws -> Void  // Email/Password: email, password
    let onGoogleSignIn: () async throws -> Void  // Google OAuth
    let onGuestMode: () -> Void
    var onDismiss: (() -> Void)?  // Optional dismiss callback for sheet presentation
    var onEmailSignUp: ((String, String) async throws -> Void)?
    var onResetPassword: ((String) async throws -> Void)?
    var isSupabaseConfigured: Bool = true

    @State var currentNonce: String?
    @State var isLoading = false
    @State var errorMessage: String?
    @State var statusMessage: String?
    @State var showEmailSignIn = false
    @State var email = ""
    @State var password = ""
    @State var isSignUp = false
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            BFColors.background(for: colorScheme).ignoresSafeArea()

            if showEmailSignIn {
                emailSignInContent
            } else {
                ViewThatFits(in: .vertical) {
                    mainSignInContent
                    ScrollView { mainSignInContent }
                }
            }

            // Loading overlay
            if isLoading {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()

                ProgressView()
                    .tint(theme.accent)
                    .scaleEffect(1.5)
            }
        }
    }

    // MARK: - Main Sign In Content

    private var mainSignInContent: some View {
        VStack(spacing: 32) {
            // Close button when dismissible
            if let onDismiss {
                HStack {
                    Spacer()
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                    .disabled(isLoading)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("signin-close-button")
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }

            Spacer()

            // MARK: - Logo & Title

            VStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(BFColors.identity)
                    .frame(width: 88, height: 88)
                    .overlay {
                        Text("B")
                            .font(BFTypography.display(48))
                            .foregroundStyle(BFColors.identityInk)
                    }

                Text("BetterFit")
                    .font(BFTypography.display)
                    .tracking(BFTypography.displayTracking)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))

                Text("Train with direction. Get better with every session.")
                    .font(BFTypography.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    .padding(.horizontal, 24)
            }

            Spacer()

            // MARK: - Sign In Options

            VStack(spacing: 16) {
                if !isSupabaseConfigured {
                    configurationBanner
                }

                // Apple Sign In Button
                SignInWithAppleButton(
                    .signIn,
                    onRequest: { request in
                        let nonce = AppleSignInNonce.random()
                        currentNonce = nonce
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = AppleSignInNonce.sha256(nonce)
                    },
                    onCompletion: { result in
                        handleSignInWithAppleResult(result)
                    }
                )
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .id(colorScheme)  // The button style does not update in place.
                .frame(height: 50)
                .cornerRadius(BFRadius.medium)
                .disabled(isLoading || !isSupabaseConfigured)
                .opacity(isSupabaseConfigured ? 1 : 0.5)
                .accessibilityIdentifier("signin-apple-button")

                // Google Sign In Button
                Button {
                    handleGoogleSignIn()
                } label: {
                    HStack {
                        Image(systemName: "g.circle.fill")
                        Text("Sign in with Google")
                    }
                }
                .buttonStyle(.bfSecondary)
                .disabled(isLoading || !isSupabaseConfigured)
                .accessibilityIdentifier("signin-google-button")

                // Email & Password Button
                Button {
                    showEmailSignIn = true
                    isSignUp = false
                    email = ""
                    password = ""
                    clearMessages()
                } label: {
                    HStack {
                        Image(systemName: "envelope.fill")
                        Text("Sign in with Email")
                    }
                }
                .buttonStyle(.bfSecondary)
                .disabled(isLoading)
                .accessibilityIdentifier("signin-email-button")

                // Guest Mode Button
                Button {
                    onGuestMode()
                } label: {
                    HStack {
                        Image(systemName: "person.fill.questionmark")
                        Text("Continue as Guest")
                    }
                }
                .buttonStyle(.bfSecondary)
                .disabled(isLoading)
                .accessibilityIdentifier("signin-guest-button")

                messages
            }
            .padding(.horizontal, 24)

            Spacer()

            // MARK: - Privacy note

            Text("We value your privacy. Guest mode stores data locally only.")
                .font(.caption)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.bottom, 20)
        }
    }
}

// MARK: - Preview

#Preview {
    SignInView(
        theme: .bold,
        onSignIn: { _, _, _, _ in
            try await Task.sleep(for: .seconds(1))
        },
        onEmailSignIn: { email, _ in
            print("Sign in with email: \(email)")
            try await Task.sleep(for: .seconds(1))
        },
        onGoogleSignIn: {
            print("Sign in with Google")
            try await Task.sleep(for: .seconds(1))
        },
        onGuestMode: {
            print("Continue as guest")
        }
    )
}
