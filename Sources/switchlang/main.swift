// switchlang — switch the keyboard layout with Caps Lock, on key down.
//
// macOS's own "Use Caps Lock to switch" drops presses shorter than ~75 ms,
// delivers the rest ~80 ms late and loses some in quick series; a system
// shortcut (Select the previous input source) switches only on key release.
// Instead Caps Lock is remapped to F18 at the HID level (hidutil
// UserKeyMapping, which arrives with no delay), and this daemon catches F18
// key down and selects the next keyboard layout right away:
//
//   Caps Lock          next selectable keyboard layout (ABC <-> Russian)
//   Shift+Caps Lock    toggle the real Caps Lock
//
// F18 itself never reaches applications. The remap is applied at start and
// again whenever a keyboard is attached (hidutil mappings do not survive
// reboots and may not reach a reconnected keyboard).
//
// While Secure Input is on (a focused password field) no event tap gets the
// key; `make install` binds F18 to the system shortcut "Select the previous
// input source" for that case, which this tap otherwise pre-empts.
//
// Needs Accessibility permission (an active event tap). Built into
// switchlang.app and installed as a LaunchAgent by `make install`.
import Carbon
import Cocoa
import IOKit.hid

let f18: Int64 = 79 // kVK_F18
let remap = #"{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x70000006D}]}"#

func log(_ s: String) {
    FileHandle.standardError.write("switchlang: \(s)\n".data(using: .utf8)!)
}

func applyRemap() {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
    p.arguments = ["property", "--set", remap]
    p.standardOutput = FileHandle.nullDevice
    do {
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 { log("hidutil exited \(p.terminationStatus)") }
    } catch {
        log("hidutil: \(error)")
    }
}

func sourceID(_ s: TISInputSource) -> String {
    let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID)!
    return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}

// Selectable keyboard layouts in the order of System Settings.
func layouts() -> [TISInputSource] {
    let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
                  kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else { return [] }
    return list
}

func switchLayout() {
    let all = layouts()
    guard all.count > 1 else { return }
    let current = sourceID(TISCopyCurrentKeyboardInputSource().takeRetainedValue())
    let i = all.firstIndex { sourceID($0) == current } ?? -1
    let next = all[(i + 1) % all.count]
    let r = TISSelectInputSource(next)
    if r != noErr { log("TISSelectInputSource \(sourceID(next)): \(r)") }
}

func toggleCapsLock() {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
    defer { IOObjectRelease(service) }
    var connect: io_connect_t = 0
    guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else {
        log("IOServiceOpen IOHIDSystem failed"); return
    }
    defer { IOServiceClose(connect) }
    var on = false
    IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &on)
    IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), !on)
}

var tap: CFMachPort?
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard event.getIntegerValueField(.keyboardEventKeycode) == f18 else {
        return Unmanaged.passUnretained(event)
    }
    if type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        if event.flags.contains(.maskShift) { toggleCapsLock() } else { switchLayout() }
    }
    return nil // swallow F18 down, repeat and up
}

// adds switchlang to the Accessibility list and asks for it once
_ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)

let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: mask, callback: callback, userInfo: nil) else {
    log("cannot create event tap: grant Accessibility to \(CommandLine.arguments[0])")
    exit(1)
}
tap = t
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
CGEvent.tapEnable(tap: t, enable: true)

// Re-apply the remap for every keyboard that appears (also fires once per
// keyboard at start).
let hid = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(hid, [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
                                    kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(hid, { _, _, _, _ in
    // let the new HID service register before hidutil looks for it
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { applyRemap() }
}, nil)
IOHIDManagerScheduleWithRunLoop(hid, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
applyRemap()

log("started")
RunLoop.main.run()
