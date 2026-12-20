# Responsiveness checks

Run `LAZARUS_DIR=/path/to/lazarus sh tests/headless/run.sh` with Free Pascal,
FPCUnit and Python 3 available. Set `FPC` to an absolute compiler path if needed.
The runner creates a private temporary directory and uses the NoGUI widget set
for RPC tests. It never starts TransGUI or reads its profile.

- The unit suite checks sorted order against full sorts in both directions,
  selection across insertions and deletions, large sizes, row lifetimes, file
  changes, queue ownership and command targets. It enables heap tracing and
  range, overflow and I/O checks. The existing RPC response tests cover gzip.
- The view test checks filters and Unicode search. Timings are means over 31
  projections, including a case where one in ten speeds changes, and 20 folder
  passes. The reference reproduces the former ID sort, copy and display sort,
  and the pairwise comparison of folder names. These are isolated operations.
  Network, JSON parsing, the rest of the form update and painting are excluded.
- The RPC test uses the real worker and bundled Synapse against an ephemeral
  loopback server. It verifies object and table replies, gzip, session negotiation,
  folder changes, ordered commands, HTTP and RPC errors, late detail responses
  and reconnection. Queued requests are discarded on disconnect. A request
  already received by the daemon may still take effect.

For a separate graphical check on a disposable profile, change folders while
a path is selected, cancel the label dialog, switch detail tabs during a slow
request and verify focus, selection, progress rendering and file actions. This
runner does not exercise a native window.
