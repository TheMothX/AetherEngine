# Modified by Crivid AS

This is AetherEngine 7.76.0 (upstream: https://github.com/superuser404notfound/AetherEngine,
tag 7.76.0, 506d3fc1) with the changes below, made by Crivid AS for the Crivid IPTV Player on
tvOS. It is distributed under the same license as upstream (LGPL-3.0 with the App Store exception,
see LICENSE).

The upstream copy is committed unchanged in its own commit; each change below is a separate commit
on top of it, so the diff against upstream is exactly those commits. All changes are marked
`CRIVID FORK` in the source.

## History

From 29 October to 27 November 2026 this directory held a fork of AetherEngine 7.15.1 with four
changes. On 27 November 2026 it was moved to 7.76.0:

- Change 1 of the 7.15.1 fork (a live HTTP 200 with a short `text/*` body is a connection-cap
  refusal, not media) is no longer carried. Upstream covers it since 7.53.0 (AE#925, holds such a
  body and decides it by its content) and 7.71.2 (a live connection that ends with 64 KiB or less
  delivered takes the reconnect ladder with backoff).
- Changes 2, 3 and 4 are carried forward, rewritten against the 7.76.0 reader.

## Changes

### 2. The host can ask what the origin last refused with (29 October 2026, carried to 7.76.0 27 November 2026)

`Sources/AetherEngine/Demuxer/OriginRequestBudget.swift` (`lastRefusalStatus`, the status argument of
`noteRefusalWitnessed`, `noteAccepted`, `recentRefusalStatus`), `Sources/AetherEngine/Demuxer/AVIOReader.swift`
(`noteOriginRefusal` passes the status to the witness; `persistentReceivedResponse` and `settleTextNotice`
call `noteAccepted`) and the new `Sources/AetherEngine/AetherEngine+CrividOriginRefusal.swift`
(`AetherEngine.recentOriginRefusal(for:within:)`):

A raw live source that is refused mid-session ends in a bare `liveSourceReset`, so the host cannot tell
an account at its connection cap from a dead channel. Upstream stamps a live refusal as a witness with a
time and no status. The witness now carries the status, an accepted answer clears it, and a public static
function returns it when it is recent. A live 2xx with a short text body (AE#925) is not accepted until
its body has been read: a notice is stamped 509, media is accepted. The Crivid player uses it to tell the
user the account is in use on another device instead of handing the stream to a second player that the
same panel refuses. The tests are in `Tests/AetherEngineTests/CrividOriginRefusalTests.swift`.

### 3. The host can ask how often a live source was cut and refused (29 October 2026, revised 30 October 2026, carried to 7.76.0 27 November 2026)

`Sources/AetherEngine/Demuxer/AVIOReader.swift` (`isLiveDenialStatus`; calls to `noteLiveDenial` and
`noteLiveAccepted` in `persistentReceivedResponse` and `settleTextNotice`),
`Sources/AetherEngine/Demuxer/OriginRequestBudget.swift` (`liveDenials`, `liveDenialPending`,
`noteLiveDenial`, `noteLiveAccepted`, `liveDenialCount`) and
`Sources/AetherEngine/AetherEngine+CrividOriginRefusal.swift` (`AetherEngine.recentLiveDenials(for:within:)`):

Measured on an Apple TV against an Xtream panel at its connection cap: the panel cuts the newest
connection with a clean end every 11-44 s, refuses the reconnect with 403 and accepts the one 1-2 s
later. The engine recovers in about a second, so nothing shows on screen while the other devices on the
account stall, and the accepted answer clears the refusal of change 2. The budget counts live refusal
rounds, a 403/429/509 or a text notice (AE#925) on a live source followed by an accepted live answer,
stamped at the accept, and a public static function returns how many fell within a window. One outage
with several refusals in a row is one round. A text notice's 2xx is not the accept that closes a round.
The Crivid player tells the user the account is in use after three rounds within 120 s of the channel
showing a picture. The tests are in `Tests/AetherEngineTests/CrividLiveDenialRoundTests.swift`.

### 4. The host can ask whether a live source answered "not found" (4 November 2026, carried to 7.76.0 27 November 2026)

`Sources/AetherEngine/Demuxer/AVIOReader.swift` (calls to `CrividDeadSource.note` in
`persistentReceivedResponse` at the first 404/410 at byte 0 and where `readPersistent` gives up, and to
`CrividDeadSource.clear` when a live answer is accepted, each only for the reader's current connection
and while it is open) and the new `Sources/AetherEngine/AetherEngine+CrividDeadSource.swift`
(`CrividDeadSource`):

A live source that answers 404 or 410 before a single byte arrives fails its open typed in 7.76.0
(`sourceRefused` with the status), but the host's own open watchdog can fire before that failure is
published, and a host that hands the URL to a second player then hands it a channel that does not
exist. The reader stamps the exact URL with that status at the first such answer at byte 0 and when it
gives up on a live source with nothing read, clears the stamp when a live answer is accepted (a live
text 2xx is not an answer until its body is read, AE#925), and the host can ask for it within a window.
403 is left out, an Xtream panel at its cap answers 403 to a fresh connection that is accepted moments
later. The Crivid player uses it to skip its second player for such a channel. Accepted cost: one
404/410 at byte 0 with no accepted answer after it is enough, also when later attempts answer something
else. The tests are in `Tests/AetherEngineTests/CrividDeadSourceTests.swift`.

### 5. AVPlayer's keep-alive connection to the local HLS server is closed after 600 requests (28 November 2026)

`Sources/AetherEngine/Network/HLSLocalServer.swift` (`maxRequestsPerConnection`, the
`maxRequestsPerConnection` argument of `init`, `requestsPerConnectionCap`, `connectionHeaderLine`, the
count in `handleConnection`, and the `Connection` line of the four response headers):

CFNetwork keeps one `nw_activity` and a string per HTTP transaction on a reused connection for as long
as the connection lives (`NWConcrete_nw_connection.activities`, found with `leaks --traceTree` on a
memgraph). AVPlayer fetches the live playlist and segments from this server about twice a second over
one keep-alive connection, so a live channel grew the app by about 290 B per request for as long as it
played: in the tvOS simulator 28 November 2026, 2602 activities after 23 minutes on one channel,
linear, on 7.15.1 and 7.76.0 alike. Upstream's note in `handleConnection` records that closing after
every request was worse (2026-05-20). The server now closes a connection at a request boundary, after
its response is out, once it has answered 600 requests (about five minutes of live). That last response
says `Connection: close`, so the player does not send its next request into the closing socket; it opens
a new connection, as it already does after `keepAliveIdleSeconds`. The test is
`keepAliveClosesAtRequestCap` in `Tests/AetherEngineTests/HLSLocalServerSlowPeerTests.swift`.

Known exception: the early chunked header a slow segment serve sends from the provider's `onSlow`
callback (`mediaSegmentSource(at:onSlow:)` in `handleRequest`) is built on that callback's queue, not on
the connection's thread, so `connectionHeaderLine` does not see `lastRequestKey` there and the header
always says `Connection: keep-alive`. When the 600th request on a connection is such a slow segment, the
player is told to keep the connection and the server closes it after that response anyway. The client
then sends its next request into a closed socket once, gets a reset, and retries on a new connection, as
it does after any server-side close. Not measured on a device; left as is because the alternative is to
thread the flag through the slow-serve callback for an event that happens at most once per five minutes.
