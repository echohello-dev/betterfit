import AuthenticationServices
import BetterFit
import SwiftUI

extension SignInView {
    // MARK: - Email Sign In Content

    var emailSignInContent: some View {
        VStack(spacing: 24) {
            // Back Button
            HStack {
                Button {
                    showEmailSignIn = false
                    email = ""
                    password = ""
                    clearMessages()
                } label: {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .foregroundStyle(theme.accent)
                }

                Spacer()

                Text(isSignUp ? "Create Account" : "Sign In")
                    .bfHeading(theme: theme, size: 18, relativeTo: .headline)
                    .foregroundStyle(theme.accent)

                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)

            Spacer()

            // Form
            VStack(spacing: 16) {
                // Email Input
                VStack(alignment: .leading, spacing: 8) {
                    Text("Email")
                        .font(.caption)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))

                    TextField("your@email.com", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("signin-email-field")
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                                .fill(BFColors.surfaceRaised(for: colorScheme))
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                                .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                        }
                }

                // Password Input
                VStack(alignment: .leading, spacing: 8) {
                    Text("Password")
                        .font(.caption)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))

                    SecureField("Password", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                        .accessibilityIdentifier("signin-password-field")
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                                .fill(BFColors.surfaceRaised(for: colorScheme))
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                                .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                        }
                }

                if isSignUp {
                    Text("Minimum \(EmailAuthValidator.minimumPasswordLength) characters")
                        .font(.caption2)
                        .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                }

                // Sign In / Sign Up Button
                Button {
                    handleEmailSignIn()
                } label: {
                    Text(isSignUp ? "Create Account" : "Sign In")
                }
                .buttonStyle(.bfPrimary)
                .disabled(email.isEmpty || password.isEmpty || isLoading)
                .accessibilityIdentifier("signin-submit-button")

                if !isSignUp && onResetPassword != nil {
                    Button("Forgot password?") {
                        handleResetPassword()
                    }
                    .font(.caption)
                    .foregroundStyle(theme.accent)
                    .disabled(isLoading)
                    .accessibilityIdentifier("signin-forgot-password")
                }

                // Toggle Sign Up / Sign In
                HStack {
                    Text(isSignUp ? "Already have an account?" : "Don't have an account?")
                        .font(.caption)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))

                    Button {
                        isSignUp.toggle()
                        clearMessages()
                    } label: {
                        Text(isSignUp ? "Sign In" : "Create Account")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.accent)
                    }
                    .accessibilityIdentifier("signin-toggle-mode")
                }
                .frame(maxWidth: .infinity, alignment: .center)

                if !isSupabaseConfigured {
                    configurationBanner
                }
                messages
            }
            .padding(.horizontal, 24)

            Spacer()
        }
    }

    // MARK: - Messages

    var configurationBanner: some View {
        Label(
            "Cloud sync needs Supabase configuration, so signing in is unavailable in this build. "
                + "You can continue as a guest.",
            systemImage: "icloud.slash"
        )
        .font(BFTypography.caption)
        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        .padding(BFSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.surfaceRaised(for: colorScheme))
        )
        .accessibilityIdentifier("signin-config-banner")
    }

    @ViewBuilder
    var messages: some View {
        if let errorMessage {
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(BFColors.danger)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("signin-error-message")
        }
        if let statusMessage {
            Text(statusMessage)
                .font(.caption)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("signin-status-message")
        }
    }

    // MARK: - Handlers

    func clearMessages() {
        errorMessage = nil
        statusMessage = nil
    }

    func handleResetPassword() {
        clearMessages()
        if let issue = EmailAuthValidator.validate(email: email) {
            errorMessage = issue.localizedDescription
            return
        }
        guard isSupabaseConfigured, let onResetPassword else {
            errorMessage = "Password reset is unavailable without cloud configuration."
            return
        }

        isLoading = true
        let address = EmailAuthValidator.normalized(email)
        Task {
            do {
                try await onResetPassword(address)
                statusMessage = "If an account exists for \(address), a reset link is on its way."
            } catch {
                errorMessage = "Couldn't send reset link: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }

    func handleGoogleSignIn() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                try await onGoogleSignIn()
                isLoading = false
                // OAuth flow will open in browser and redirect back via betterfit:// URL
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = "Google sign in failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func handleSignInWithAppleResult(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard
                let appleIDCredential = authorization.credential
                    as? ASAuthorizationAppleIDCredential,
                let identityToken = appleIDCredential.identityToken,
                let tokenString = String(data: identityToken, encoding: .utf8),
                let nonce = currentNonce
            else {
                errorMessage = "Unable to fetch identity token or nonce"
                return
            }

            isLoading = true
            clearMessages()

            Task {
                do {
                    try await onSignIn(
                        tokenString, nonce, appleIDCredential.fullName, appleIDCredential.user)
                    isLoading = false
                } catch {
                    await MainActor.run {
                        isLoading = false
                        errorMessage = "Sign in failed: \(error.localizedDescription)"
                    }
                }
            }

        case .failure(let error):
            let authError = error as? ASAuthorizationError
            if authError?.code != .canceled {
                errorMessage = "Sign in failed: \(error.localizedDescription)"
            }
        }
    }

    func handleEmailSignIn() {
        clearMessages()
        if let issue = EmailAuthValidator.validate(email: email, password: password, isSignUp: isSignUp) {
            errorMessage = issue.localizedDescription
            return
        }
        let creatingAccount = isSignUp
        guard isSupabaseConfigured, let action = creatingAccount ? onEmailSignUp : onEmailSignIn else {
            errorMessage = "Email sign in is unavailable without cloud configuration."
            return
        }

        isLoading = true
        Task {
            do {
                try await action(EmailAuthValidator.normalized(email), password)
                // A signed-in user dismisses this sheet; otherwise confirmation is pending.
                if creatingAccount {
                    statusMessage = "Check your email to confirm your account, then sign in."
                }
            } catch {
                errorMessage = "Authentication failed: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }
}
