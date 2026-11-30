# switchlang

**English** | [Русский](README.ru.md)

Switch the keyboard layout with Caps Lock on macOS — on key down, with no missed presses.

| Key | Action |
| --- | --- |
| Caps Lock | next enabled layout (ABC ⇄ Russian) |
| Shift+Caps Lock | regular Caps Lock |

## Why

The built-in option "Use the Caps Lock key to switch to and from ABC" on macOS 27.0.1
(measured on a MacBook built-in keyboard and on a ZSA Moonlander):

- presses shorter than ~75 ms are lost entirely;
- the rest reach the system ~80 ms after the press, and the layout changes only on key release;
- in a fast series (~200 ms between presses) some presses do not switch the layout.

The system shortcut "Select the previous input source" also fires only on key release:
the first letter typed after Caps goes out in the old layout.

## How it works

1. `hidutil` remaps Caps Lock to F18 at the HID level, which removes the Caps Lock delay.
   The remap is applied at start and whenever a keyboard is attached.
2. An active event tap catches F18 key down and calls `TISSelectInputSource` right away.
   F18 never reaches applications.
3. While Secure Input is on (a focused password field, for example in Chrome), macOS passes keys
   to neither an event tap nor IOHIDManager, even when the app with the field is in the background.
   For that case `make install` binds F18 to the system shortcut "Select the previous input source":
   it switches on key release, but it works under Secure Input too. Otherwise switchlang catches F18
   first, and the shortcut does not fire. To see who holds Secure Input:
   `ioreg -l -w0 | rg -o 'kCGSSessionSecureInputPID"=[0-9]+'`.

Measured: 89/89 presses, the layout switches 10 ms after the press on average (26 ms at most).

## Build and install

Requires Xcode Command Line Tools (Swift 5.9+) and macOS 13+.

```sh
make            # build/switchlang.app
make install    # ~/Applications/switchlang.app + LaunchAgent com.falaleev.switchlang
```

After `make install`, grant access: System Settings → Privacy & Security → Accessibility → switchlang.
The agent restarts every 10 s and picks up the permission on its own. Turn off the built-in
Caps Lock switching in the keyboard settings.

The default signature is ad-hoc: macOS ties the permission to that exact build, so it has to be
granted again after every reinstall. With a real certificate the permission survives rebuilds:

```sh
make install SIGN_IDENTITY="Apple Development: …"
```

## Maintenance

```sh
make status     # agent state in launchd
make log        # ~/Library/Logs/switchlang.log
make run        # run the build in the terminal (stop the agent first)
make uninstall  # remove the agent, the app, the Caps Lock remap and the F18 shortcut
```
