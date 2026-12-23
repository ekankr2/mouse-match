# mouse-match

Get Windows mouse sensitivity on a Mac.

A background program that makes a Logitech G102 on macOS feel the same as it does on Windows.
It runs the Windows 11 "Enhance pointer precision" cursor math on every mouse report and moves the cursor accordingly.

Works alongside Logitech G HUB. Keep G HUB running and set DPI and polling rate there as usual; mouse-match only replaces the macOS cursor acceleration.

## Settings

Constants at the top of `mousematch.swift`.

- `pointerSpeed = 10`: Windows pointer speed 10/20
- `displayDpi = 120`: Windows display scaling of 125% (100% = 96, 150% = 144)
- `vendorID`, `productID`: the G102. For another mouse, look up its IDs with `hidutil list` and replace them
- Use the same mouse DPI and polling rate on both OSes (tested at 1000 DPI / 1000 Hz)

## Build and run

```sh
swiftc -O mousematch.swift -o mousematch
swiftc -O measure.swift -o measure
swiftc -O stutter.swift -o stutter
./mousematch --test 20   # active for 20 seconds, then reverts
```

To keep it running, register it as a LaunchAgent (`~/Library/LaunchAgents/kr.eklab.mousematch.plist`, RunAtLoad).
It needs the Accessibility and Input Monitoring permissions. After a rebuild, both permissions have to be removed and added again.

```sh
launchctl kickstart gui/$(id -u)/kr.eklab.mousematch      # start
launchctl kill SIGTERM gui/$(id -u)/kr.eklab.mousematch   # stop (back to the default macOS feel)
./verify.sh   # while running: compare real cursor travel with the engine's prediction
```

## Why it works this way

- macOS acceleration is turned off with `HIDMouseAcceleration = -65536`, which gives 1 count = 1 pt (measured: 1.000). `HIDPointerAcceleration` has no effect on mice, and the "Pointer acceleration" switch in System Settings is a different mode whose ratio drifts between 0.33 and 0.92 depending on speed.
- Input comes from raw HID reports, not CGEvent deltas. About 20% of event deltas disagree with the reports, and 7% are two reports merged into one. The Windows math works per report, so merging changes the result.
- Changing only `event.location` leaves the on-screen cursor moving separately by the raw amount. So every event also moves the real cursor with `CGWarpMouseCursorPosition`.
- While the mouse is moving, the position the system writes into the event is ignored. Events computed before the warp are still in the queue, so 30% of those positions are off. The real cursor position is read again only when movement resumes after a 0.1 s pause.
- The LaunchAgent plist must have `ProcessType = Interactive`. Without it the process runs at priority 20 (utility) and the cursor stutters when other apps are busy. With it, the priority is 31.
- The trackpad is left alone by converting events only when the G102 has reported within the last 0.1 s.

## Open issue: occasional stutter

- Symptom: the G102 keeps reporting at 1000 Hz, but WindowServer produces no cursor event for 17–23 ms. It happens about once per 5 seconds of movement (4 times in 20 minutes of monitoring). Delivery delay was 0 ms and the event tap was never disabled, so slow computation in mousematch is not the cause.
- With the program off, there were 0 occurrences in 23 seconds of movement. The leading theory is that the warp call on every event keeps WindowServer busy, but this is not confirmed.
- The method can be switched through `EnvironmentVariables` in the plist, with no rebuild: `MM_NOASSOC=1` skips `CGAssociateMouseAndMouseCursorPosition` after a warp (in use now), and `MM_WARPHZ=250` caps the warp rate (not in use, next candidate).
- To measure: leave `./stutter [seconds]` running for a long time during normal use and compare the number of "event gap" lines relative to time spent moving. `ab.sh` and `abc.sh` are for short comparisons.

## Verification

- Engine: output matches the original C++ engine on 200,000 random reports.
- Running in the background: real cursor travel 52,087 pt vs. 52,128 pt predicted by the engine (0.1%).
- Never compared directly against a real Windows machine. Dragging and games are untested.

## Credits

The cursor math is a Swift port of the engine in [junaga/windows-pointer-linux](https://github.com/junaga/windows-pointer-linux) (BSD-3-Clause). The full license is in `LICENSE-windows-pointer-linux`.
