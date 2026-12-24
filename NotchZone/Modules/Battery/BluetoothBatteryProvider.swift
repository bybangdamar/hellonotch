import Foundation
import IOKit

enum BluetoothDeviceCategory: String, Sendable {
    case headphones
    case keyboard
    case mouse
    case trackpad
    case other

    var symbolName: String {
        switch self {
        case .headphones:
            return "airpodspro"
        case .keyboard:
            return "keyboard"
        case .mouse:
            return "computermouse"
        case .trackpad:
            return "trackpad"
        case .other:
            return "dot.radiowaves.left.and.right"
        }
    }
}

struct BluetoothBatteryDevice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let category: BluetoothDeviceCategory
    let batteryPercent: Int
    let isCharging: Bool?
}

enum BluetoothBatteryProvider {
    /// Queries connected Bluetooth accessories using native read-only IOKit registry data
    /// (zero Bluetooth permission prompts, zero subprocess overhead).
    static func fetchDevices(completion: @escaping ([BluetoothBatteryDevice]) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            var devicesByID: [String: BluetoothBatteryDevice] = [:]

            // Query AppleDeviceManagementHIDEventService (Magic Keyboard, Trackpad, Mouse, AirPods, etc.)
            collectDevices(matchingClass: "AppleDeviceManagementHIDEventService", into: &devicesByID)
            // Also check IOBluetoothHIDDriver / IOHIDDevice as fallback for third-party Bluetooth HID devices
            collectDevices(matchingClass: "IOBluetoothHIDDriver", into: &devicesByID)
            collectDevices(matchingClass: "IOHIDDevice", requireBluetoothTransport: true, into: &devicesByID)
            // Fallback for Bluetooth audio headphones (e.g. Baseus, Sony, Beats) via system_profiler JSON
            collectViaSystemProfiler(into: &devicesByID)

            let sorted = devicesByID.values.sorted {
                if $0.category != $1.category {
                    return $0.category.rawValue < $1.category.rawValue
                }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }

            DispatchQueue.main.async {
                completion(sorted)
            }
        }
    }

    private static func collectDevices(
        matchingClass className: String,
        requireBluetoothTransport: Bool = false,
        into devicesByID: inout [String: BluetoothBatteryDevice]
    ) {
        guard let matching = IOServiceMatching(className) else { return }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }

            var propertiesRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let props = propertiesRef?.takeRetainedValue() as? [String: Any] else {
                continue
            }

            if requireBluetoothTransport {
                let transport = (props["Transport"] as? String)?.lowercased() ?? ""
                guard transport.contains("bluetooth") else { continue }
            }

            // BatteryPercent key (Apple accessories & standard HID devices)
            let rawPercent: Int?
            if let bp = props["BatteryPercent"] as? Int {
                rawPercent = bp
            } else if let bp = props["BatteryPercent"] as? Double {
                rawPercent = Int(bp.rounded())
            } else if let level = props["BatteryLevel"] as? Int {
                rawPercent = level
            } else {
                rawPercent = nil
            }

            guard let percent = rawPercent, (0...100).contains(percent) else { continue }

            let name = ((props["Product"] as? String)
                ?? (props["DeviceName"] as? String)
                ?? (props["ProductName"] as? String)
                ?? "Bluetooth Device")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }

            // Skip built-in MacBook internal trackpad/keyboard entries if reported without Bluetooth transport
            let lowerName = name.lowercased()
            if lowerName.contains("internal keyboard") || lowerName.contains("apple internal") {
                continue
            }

            let deviceAddress = (props["DeviceAddress"] as? String)
                ?? (props["SerialNumber"] as? String)
                ?? (props["BD_ADDR"] as? String)
                ?? name.lowercased()

            let isCharging: Bool? = (props["BatteryCharging"] as? Bool)
                ?? (props["IsCharging"] as? Bool)

            let category = detectCategory(name: name, props: props)
            let device = BluetoothBatteryDevice(
                id: deviceAddress,
                name: name,
                category: category,
                batteryPercent: percent,
                isCharging: isCharging
            )

            // Prefer richer entries (e.g. from AppleDeviceManagementHIDEventService)
            if devicesByID[deviceAddress] == nil {
                devicesByID[deviceAddress] = device
            }
        }
    }

    private static func detectCategory(name: String, props: [String: Any]) -> BluetoothDeviceCategory {
        let lower = name.lowercased()
        if lower.contains("airpods") || lower.contains("beats") || lower.contains("headphone") || lower.contains("buds") || lower.contains("sony") && lower.contains("wh-") || lower.contains("wf-") {
            return .headphones
        }
        if lower.contains("keyboard") {
            return .keyboard
        }
        if lower.contains("mouse") {
            return .mouse
        }
        if lower.contains("trackpad") {
            return .trackpad
        }
        if let usage = props["PrimaryUsage"] as? Int {
            switch usage {
            case 2: return .mouse
            case 6: return .keyboard
            default: break
            }
        }
        return .other
    }

    private static func collectViaSystemProfiler(into devicesByID: inout [String: BluetoothBatteryDevice]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = root["SPBluetoothDataType"] as? [[String: Any]] else {
                return
            }

            for entry in entries {
                guard let connectedList = entry["device_connected"] as? [[String: Any]] else { continue }
                for item in connectedList {
                    for (deviceName, rawInfo) in item {
                        guard let info = rawInfo as? [String: Any] else { continue }
                        let percentString = (info["device_batteryLevelMain"] as? String)
                            ?? (info["device_batteryLevelCase"] as? String)
                            ?? (info["device_batteryLevelLeft"] as? String)
                            ?? (info["device_batteryLevelRight"] as? String)
                        guard let percentString else { continue }

                        let digits = percentString.filter(\.isNumber)
                        guard let percent = Int(digits), (0...100).contains(percent) else { continue }

                        let address = (info["device_address"] as? String) ?? deviceName.lowercased()
                        guard devicesByID[address] == nil else { continue }

                        let minorType = (info["device_minorType"] as? String)?.lowercased() ?? ""
                        let category: BluetoothDeviceCategory
                        if minorType.contains("headphone") || minorType.contains("headset") || minorType.contains("earbud") {
                            category = .headphones
                        } else if minorType.contains("keyboard") {
                            category = .keyboard
                        } else if minorType.contains("mouse") {
                            category = .mouse
                        } else if minorType.contains("trackpad") {
                            category = .trackpad
                        } else {
                            category = detectCategory(name: deviceName, props: [:])
                        }

                        devicesByID[address] = BluetoothBatteryDevice(
                            id: address,
                            name: deviceName.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: category,
                            batteryPercent: percent,
                            isCharging: nil
                        )
                    }
                }
            }
        } catch {
            return
        }
    }
}
