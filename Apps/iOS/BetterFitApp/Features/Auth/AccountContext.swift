import SwiftUI

// MARK: - Account Context

/// Account details for screens below the app root, such as Settings.
struct AccountContext: Equatable {
    let methodLabel: String
    var email: String?
    var displayName: String?
    /// Nil for guests, who have no account to delete.
    var deleteAccount: (@MainActor () async throws -> Void)?

    /// Closures can't be compared. Ignore their identity so rebuilding the context at the
    /// app root doesn't invalidate every reader.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.methodLabel == rhs.methodLabel && lhs.email == rhs.email
            && lhs.displayName == rhs.displayName
            && (lhs.deleteAccount == nil) == (rhs.deleteAccount == nil)
    }
}

private struct AccountContextKey: EnvironmentKey {
    static let defaultValue: AccountContext? = nil
}

extension EnvironmentValues {
    var accountContext: AccountContext? {
        get { self[AccountContextKey.self] }
        set { self[AccountContextKey.self] = newValue }
    }
}
