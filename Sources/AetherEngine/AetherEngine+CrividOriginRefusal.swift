import Foundation

/// CRIVID FORK (not upstream): what a raw live source was last refused with.
///
/// A live raw TS source that is refused mid-session ends in a bare `liveSourceReset`, and a refused
/// open in a typed failure the host may not see before its own watchdog fires, so a host cannot tell
/// an account at its connection cap from a dead channel in time. The reader stamps every 429/503/509
/// (and the text notice AE#925 reads as a 509) in the shared budget; this reads the status of that
/// stamp. The answer for a cap is to wait or tell the user, not to hand the URL to a second player,
/// which the same panel refuses.
extension AetherEngine {
    /// The HTTP status the origin of `url` last refused a request with, if that was within `seconds`
    /// and no accepted answer came after it.
    nonisolated public static func recentOriginRefusal(for url: URL, within seconds: TimeInterval) -> Int? {
        OriginRequestBudget.shared.recentRefusalStatus(url, within: seconds)
    }
}
