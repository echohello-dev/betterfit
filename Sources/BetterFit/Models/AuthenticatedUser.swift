import Foundation

/// The account identity exposed to BetterFit clients.
public struct AuthenticatedUser: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let email: String?

    public init(id: UUID, email: String?) {
        self.id = id
        self.email = email
    }
}
