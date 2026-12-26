import AppKit
@preconcurrency import Carbon.HIToolbox

/// 找出当前键盘布局里打出 Q 的那个键，AZERTY 等布局不会认错。
@MainActor
enum KeyboardLayout {
    static let didChange = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
    private static let qwertyQ = 12

    static func quitKeyCode() -> Int64 {
        #if DEBUG
        if let override = TestHooks.quitKeyCode { return override }
        #endif
        guard
            let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return Int64(qwertyQ) }

        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return Int64(qwertyQ) }
            let codes = [qwertyQ] + (0..<128).filter { $0 != qwertyQ }
            return Int64(codes.first { character(for: $0, in: layout) == "q" } ?? qwertyQ)
        }
    }

    private static func character(for keyCode: Int, in layout: UnsafePointer<UCKeyboardLayout>) -> String {
        var deadKeys: UInt32 = 0
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(
            layout, UInt16(keyCode), UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8) & 0xFF,
            UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
            &deadKeys, buffer.count, &length, &buffer)
        guard status == noErr else { return "" }
        return String(utf16CodeUnits: buffer, count: length).lowercased()
    }
}
