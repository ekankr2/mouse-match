# MouseMatch

Your Mac mouse, moving exactly like it does on Windows.

**[Download and try it in your browser](https://eklab.kr/software/mouse-match/en/)** ([한국어](https://eklab.kr/software/mouse-match/), [中文](https://eklab.kr/software/mouse-match/zh/))

macOS and Windows turn the same hand movement into different cursor movement. MouseMatch runs the Windows math on every report your mouse sends, so the cursor goes where it would go on Windows. Pick the values you use there: pointer speed, *Enhance pointer precision*, and display scale.

- **Any mouse.** USB or Bluetooth, any DPI, any polling rate. Set the same DPI and polling rate as on Windows, for example in G HUB, which can stay open.
- **The trackpad stays as it is.**
- Lives in the menu bar. macOS 13 or later, Apple silicon and Intel. English, Korean, Chinese.

## Permissions

macOS asks for two: **Accessibility** to move the cursor, **Input Monitoring** to read mouse movement. MouseMatch asks the system for movement only and never receives a key press. It has no network code.

## Build

```sh
./build.sh   # needs only the Xcode command line tools
./test.sh
```

## How it works

- The Windows math works per report, on raw counts. That is why any DPI and polling rate matches: the same report gives the same result on both systems.
- Movement is read from raw HID reports instead of mouse events. About 20% of event deltas disagree with the reports, and 7% are two reports merged into one, which changes the result.
- macOS acceleration is turned off with `HIDMouseAcceleration = -65536` (1 count = 1 point) and put back when the app quits.
- Changing the position in an event only tells programs where the cursor is. The cursor itself has to be placed with `CGWarpMouseCursorPosition`.
- Windows moves the cursor in physical pixels, macOS in points. The app converts using the main display.
- Loading the Windows curve into macOS itself would be neater, but macOS accepts custom curves only from its own programs (checked on macOS 27).

## What was checked

- The math gives the same output as the original C++ engine on 200,000 random reports, at six different settings (`test.sh`).
- Never compared side by side with a real Windows PC. Games are untested.

## Credits

The *Enhance pointer precision* math is a Swift port of the engine in [junaga/windows-pointer-linux](https://github.com/junaga/windows-pointer-linux) (BSD-3-Clause, see `LICENSE-windows-pointer-linux`).
