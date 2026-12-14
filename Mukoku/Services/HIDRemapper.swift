#if os(macOS)
import Foundation
import IOKit

struct KeyboardDevice: Identifiable, Hashable {
    let id: String
    let name: String
    let vendorID: Int
    let productID: Int
    let transport: String

    var isHHKB: Bool {
        vendorID == KarabinerImporter.hhkbVendorID || name.uppercased().contains("HHKB")
    }

    var scope: DeviceScope {
        .device(vendorID: vendorID, productID: productID, name: name)
    }

    var displayName: String {
        let via = transport.isEmpty ? "" : " · \(transport)"
        return "\(name)\(via)"
    }
}

/// Key → key remapping through macOS's own `hidutil` (no driver, nothing installed).
/// Mappings last until logout / reboot, so Mukoku re-applies them on launch and clears them on quit.
enum HIDRemapper {
    static let toolPath = "/usr/bin/hidutil"

    static func mappingJSON(_ remaps: [SimpleRemap]) -> String {
        var seen = Set<KeyID>()
        var entries: [String] = []
        for remap in remaps where remap.enabled {
            guard !seen.contains(remap.from),
                  let source = remap.from.info?.hidValue,
                  let destination = remap.to.info?.hidValue else { continue }
            seen.insert(remap.from)
            entries.append("{\"HIDKeyboardModifierMappingSrc\":\(source),\"HIDKeyboardModifierMappingDst\":\(destination)}")
        }
        return "{\"UserKeyMapping\":[" + entries.joined(separator: ",") + "]}"
    }

    static func matchingJSON(_ scope: DeviceScope) -> String? {
        switch scope {
        case .allKeyboards:
            return nil
        case .device(let vendorID, let productID, _):
            return "{\"VendorID\":\(vendorID),\"ProductID\":\(productID)}"
        }
    }

    @discardableResult
    static func apply(_ remaps: [SimpleRemap], scope: DeviceScope) -> (ok: Bool, message: String) {
        var arguments = ["property"]
        if let matching = matchingJSON(scope) {
            arguments += ["--matching", matching]
        }
        arguments += ["--set", mappingJSON(remaps)]
        let result = run(arguments)
        let message = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return (result.status == 0, message)
    }

    static func clear(scope: DeviceScope) {
        apply([], scope: scope)
    }

    static func run(_ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: toolPath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    /// Keyboards currently attached (reads the IORegistry; needs no permission).
    static func keyboards() -> [KeyboardDevice] {
        guard let matching = IOServiceMatching("IOHIDDevice") else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var result: [KeyboardDevice] = []
        var seen = Set<String>()
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            let usagePage = property(service, "PrimaryUsagePage") as? Int
            let usage = property(service, "PrimaryUsage") as? Int
            guard usagePage == 1, usage == 6 else { continue }   // Generic Desktop / Keyboard

            let name = (property(service, "Product") as? String) ?? "未知键盘"
            let vendor = (property(service, "VendorID") as? Int) ?? 0
            let product = (property(service, "ProductID") as? Int) ?? 0
            let transport = (property(service, "Transport") as? String) ?? ""
            if vendor == 0 && product == 0 { continue }
            let id = "\(vendor):\(product):\(name)"
            if seen.contains(id) { continue }
            seen.insert(id)
            result.append(KeyboardDevice(id: id, name: name, vendorID: vendor, productID: product, transport: transport))
        }
        return result.sorted { lhs, rhs in
            if lhs.isHHKB != rhs.isHHKB { return lhs.isHHKB }
            return lhs.name < rhs.name
        }
    }

    private static func property(_ service: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
#endif
