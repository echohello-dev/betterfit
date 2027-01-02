import SwiftUI

// MARK: - Settings Account Section

/// Sign-in method, sign out and two-step account deletion.
struct SettingsAccountSection: View {
    let onSignOut: (() -> Void)?
    let onDeleteAccount: (() -> Void)?

    @Environment(\.accountContext) private var account
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var confirmingDelete = false
    @State private var confirmingPermanentDelete = false
    @State private var isDeleting = false
    @State private var deleteError: String?

    // MARK: - Actions Availability

    private var deleteAction: (@MainActor () async throws -> Void)? {
        if let account { return account.deleteAccount }
        return onDeleteAccount.map { action in { action() } }
    }

    /// Guests have nothing to sign out of.
    private var signOutAction: (() -> Void)? {
        if let account, account.deleteAccount == nil { return nil }
        return onSignOut
    }

    // MARK: - View

    var body: some View {
        if account != nil || onSignOut != nil || onDeleteAccount != nil {
            SettingsSection(
                title: "Account",
                systemImage: "person.crop.circle",
                tint: BFColors.accent
            ) {
                VStack(spacing: 0) {
                    if let account {
                        accountMethodRow(account)
                    }
                    if let signOutAction {
                        if account != nil { SettingsDivider() }
                        signOutButton(signOutAction)
                    }
                    if deleteAction != nil {
                        if account != nil || signOutAction != nil { SettingsDivider() }
                        deleteAccountButton
                    }
                }
            }
            .interactiveDismissDisabled(isDeleting)
            .alert(
                "Couldn't delete account",
                isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteError ?? "")
            }
        }
    }

    // MARK: - Rows

    private func accountMethodRow(_ account: AccountContext) -> some View {
        let isGuest = account.deleteAccount == nil
        let identity = [account.displayName, account.email].compactMap { $0 }.joined(separator: " · ")
        return SettingsStaticRow(
            title: "Sign-in method",
            subtitle: isGuest ? "Workouts stay on this device" : (identity.isEmpty ? nil : identity),
            value: account.methodLabel
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings-account-method")
    }

    private func signOutButton(_ action: @escaping () -> Void) -> some View {
        Button(role: .destructive) {
            action()
            dismiss()
        } label: {
            SettingsRowContent(
                title: "Sign Out",
                subtitle: "Sign out of this account on this device",
                trailing: AnyView(
                    Image(systemName: "arrow.right.square")
                        .font(.body)
                        .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(isDeleting)
        .accessibilityIdentifier("settings-sign-out")
    }

    private var deleteAccountButton: some View {
        Button(role: .destructive) {
            confirmingDelete = true
        } label: {
            SettingsRowContent(
                title: "Delete Account",
                subtitle: "Permanently remove your account and data",
                trailing: AnyView(
                    Group {
                        if isDeleting {
                            ProgressView()
                        } else {
                            Image(systemName: "trash")
                                .font(.body)
                                .foregroundStyle(BFColors.danger)
                        }
                    }
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(isDeleting)
        .accessibilityIdentifier("settings-delete-account")
        .alert("Delete your account?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) { confirmingPermanentDelete = true }
        } message: {
            Text("This removes your account, workout history and plans.")
        }
        .background {
            // A second view so the two alerts don't replace each other.
            Color.clear
                .alert("This can't be undone", isPresented: $confirmingPermanentDelete) {
                    Button("Cancel", role: .cancel) {}
                    Button("Delete Permanently", role: .destructive) { performDelete() }
                } message: {
                    Text("Your data cannot be recovered after deletion.")
                }
        }
    }

    // MARK: - Actions

    private func performDelete() {
        guard let deleteAction else { return }
        isDeleting = true
        Task {
            do {
                try await deleteAction()
                dismiss()
            } catch {
                deleteError = error.localizedDescription
            }
            isDeleting = false
        }
    }
}
