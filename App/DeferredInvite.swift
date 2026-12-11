import AuthenticationServices
import SwiftUI

/// Safari remembers an invitation before installation. The user explicitly
/// resumes it in an authentication session, using the same first-party cookie.
@MainActor final class DeferredInvite: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?
  func recover() async throws -> URL {
    guard let url = URL(string: "https://" + SettingsKey.value("RAFT_LINK_HOST") + "/resume") else {
      throw AppIssue("Invitation recovery is unavailable.")
    }
    return try await withCheckedThrowingContinuation { continuation in
      session = ASWebAuthenticationSession(url: url, callbackURLScheme: "raft") {
        [weak self] url, error in
        Task { @MainActor in self?.session = nil }
        if let url {
          continuation.resume(returning: url)
        } else {
          continuation.resume(throwing: error ?? AppIssue("Paste the invitation link to continue."))
        }
      }
      session?.presentationContextProvider = self
      session?.prefersEphemeralWebBrowserSession = false
      if session?.start() != true {
        session = nil
        continuation.resume(throwing: AppIssue("Paste the invitation link to continue."))
      }
    }
  }
  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
      ?? ASPresentationAnchor()
  }
}
