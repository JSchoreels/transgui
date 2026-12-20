# Cocoa menu tracking checks

Run `sh tests/macos/run.sh` from the repository root on macOS with Clang
and Free Pascal with CocoaAll. Set `FPC` to an alternate compiler if needed.
The runner creates a temporary build directory and runs two isolated programs.
Neither starts TransGUI, connects to a server or uses the TransGUI profile.

The default mode does not create an NSApplication. First, checkmenu tests
the production observer against simulated senders. Then menulab uses real
NSEvent objects and checks five scenarios with 166,195 events each.

| Scenario | Expected result |
| --- | --- |
| 0 | All events survive until the outer pool drains. |
| 1 | Each local pool releases its event. |
| 2 | A collection keeps the events alive across the drain until cleared. |
| 3 | Cancellation without an end notification is detected independently of loop return. |
| 4 | An end notification delivered after cancellation is recorded once. |

## Optional visible check

Run `sh tests/macos/run.sh --visible-menu` on a graphical test desktop.
It runs checkmenu and a real popup instead of the five simulated scenarios.
The popup may take focus. Leave it untouched. The test requests cancellation
after 400 ms. A fallback at 850 ms counts as a failure. A four-second process
timeout covers a stuck run loop.

The test host exposes the popup as its main menu and posts the deactivation
notification with itself as sender. AppKit handles tracking, cancellation and
menu notifications. This exercises the Pascal observer without changing the
system menu bar. A real app switch, the menu bar and the Lazarus event loop
still need separate coverage.

## Reading the output

The test separates cancellation, end notification, return from the popup,
outer pool drain and a fresh callback in the default run loop mode.
Only the test process receives the synthetic application-defined events.
The queue probe counts remaining markers after the menu closes.

- `live` counts weak references to the original synthetic objects. Their
  lifetime can differ from that of events returned from the queue.
- `observedLive` counts weak references still valid among events dequeued by
  nextEvent during tracking. Repeated references can refer to the same object.
  Private copies made inside AppKit are outside this sample.
- Heap and physical footprint values are deltas in KiB. Allocation caches
  and weak-reference bookkeeping affect them. They are diagnostic information,
  not pass criteria.
