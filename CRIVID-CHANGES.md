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
