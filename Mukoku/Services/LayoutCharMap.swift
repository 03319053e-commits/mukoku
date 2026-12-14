#if os(macOS)
import Carbon
import Foundation

/// Character → key table for the current ASCII-capable keyboard layout (US, ABC, Dvorak …),
/// so menu key equivalents like "/" or "+" land on the right physical key.
enum LayoutCharMap {
    static func current() -> [String: KeyResolver.LayoutEntry] {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return [:]
        }
        guard let rawData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return [:]
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(rawData).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(layoutData) else { return [:] }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)

        let keyboardType = UInt32(LMGetKbdType())
        let shiftState = UInt32((shiftKey >> 8) & 0xFF)
        let options = OptionBits(1 << kUCKeyTranslateNoDeadKeysBit)
        var map: [String: KeyResolver.LayoutEntry] = [:]

        for info in KeyCatalog.all {
            guard let vk = info.vk else { continue }
            guard info.category == .letter || info.category == .number || info.category == .symbol else { continue }
            for (state, isShifted) in [(UInt32(0), false), (shiftState, true)] {
                var deadKeyState: UInt32 = 0
                var length = 0
                let maxLength = 4
                var chars = [UniChar](repeating: 0, count: maxLength)
                let status = UCKeyTranslate(layout, UInt16(vk), UInt16(kUCKeyActionDisplay), state,
                                            keyboardType, options, &deadKeyState, maxLength, &length, &chars)
                guard status == 0, length > 0 else { continue }
                let text = String(utf16CodeUnits: chars, count: length)
                if map[text] == nil {
                    map[text] = KeyResolver.LayoutEntry(key: info.id, shift: isShifted)
                }
            }
        }
        return map
    }
}
#endif
