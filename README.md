# DuoPrompter

A teleprompter for iPhone Duo. You record with the **rear cameras** while the script scrolls on the **outer screen**, which faces you. It also works on any iPhone in front-camera mode.

## Build

1. On a Mac with Xcode 27.1 or later: `brew install xcodegen`, then run `xcodegen` in this folder.
2. Open `DuoPrompter.xcodeproj`. Under Signing & Capabilities, pick your team and change the bundle ID from `com.example.duoprompter`.
3. Build to your iPhone Duo. The simulator has no camera, so the outer-display path only works on the device.

**If step 3 fails in `Duo/OuterDisplayAccessory.swift`:** That file holds the only code I couldn't check against Apple's real SDK. The API names (`sceneAccessory`, `CameraCaptureAccessory`, `onAvailabilityChange`) came from secondhand write-ups. Use Xcode autocomplete on `.sceneAccessory` to find the real signature and fix it there. Or delete `DUO_ACCESSORY` from `SWIFT_ACTIVE_COMPILATION_CONDITIONS` in `project.yml`; front-camera mode still works without it.

## How to use it

- **Scripts:** Tap a script to record it. Swipe right or long-press to edit. Your scripts are saved in a JSON file in the app's Documents folder.
- **Rear + outer screen (default):** Open the phone flat and point the rear cameras at yourself. The inner screen shows the camera preview and a small copy of the script for whoever is operating. The outer screen shows the large script. The status pill tells you whether the system is showing the outer-screen content.
- **Front camera:** The script fills the top of the screen, right under the lens, so your eyes stay near it.
- **Follow my voice** (on by default): the app listens as you read and scrolls to the words you've said, dimming the ones you've read. If you go off script, scrolling holds still and both screens show "Off script". When you pick the script back up, scrolling resumes from there. If you skip a few words or a sentence, it picks up where you rejoin the script. Re-reading a line works too. Recognition runs on-device, so it doesn't need a network connection. Turn it off in settings to scroll at a fixed speed.
- **Speed** (when not following your voice) is in words per minute (default 150), so both screens stay on the same words even though their lines wrap differently.

### Hands-free controls (your back is to the inner screen)

| Input | Action |
|---|---|
| Volume down / Camera Control | Start a take (after a countdown). While recording, pause or resume. |
| Volume up | Jump back 10 words |
| Keyboard or Bluetooth page-turner: space/return | Same as volume down |
| ↑ / ↓ | ±10 wpm |
| ← → / Page Up/Down | Jump back or forward 15 words |
| Esc | Stop the take |

Takes are recorded at 4K when the camera supports it (otherwise 1080p) with stabilization on, and are never mirrored. They're saved to Photos, or you can tap the status message to share the file.

## Known limits

- The system decides when to show outer-screen content. It reportedly requires the phone open, the app full screen and in the foreground, and the camera running. If the outer screen goes away during a take, scrolling pauses so you don't lose your place.
- Voice following needs 2 to 3 words in a row from the script before it moves, so it lags you by about a word. Numbers and names the recognizer spells differently ("10" vs "ten") are skipped, and it catches up on the next words.
- Scrolling maps word position to height evenly, so long paragraph breaks can put the reading line a little ahead of or behind the dimmed words.
