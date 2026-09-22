import Foundation

/// Persists the devices a user has pinned to the top of the device menu.
///
/// Pins are keyed by device name rather than by a resolved address so that a
/// pinned device survives going offline: the name is stable, while the host is
/// only known while Bonjour is advertising the device.
enum PinnedDeviceStorage {

    /// User pins. Deliberately *not* the same key as the managed
    /// `pinnedDevices` preference: a key delivered by a configuration profile
    /// is forced and cannot be written back, so the two must not collide.
    private static let userPinsKey = "userPinnedDevices"

    /// Last known host per device name, so an offline pin can still be woken.
    private static let hostCacheKey = "pinnedDeviceHosts"

    static var userDefaults: UserDefaults = .standard

    // MARK: - Pins

    static func userPinnedNames() -> [String] {
        userDefaults.stringArray(forKey: userPinsKey) ?? []
    }

    static func isPinned(_ name: String) -> Bool {
        userPinnedNames().contains(name)
    }

    static func pin(_ name: String) {
        var names = userPinnedNames()
        guard !names.contains(name) else { return }
        names.append(name)
        userDefaults.set(names, forKey: userPinsKey)
    }

    static func unpin(_ name: String) {
        let names = userPinnedNames().filter { $0 != name }
        userDefaults.set(names, forKey: userPinsKey)
    }

    static func togglePin(_ name: String) {
        if isPinned(name) {
            unpin(name)
        } else {
            pin(name)
        }
    }

    // MARK: - Host cache

    /// Record where a device was last seen so it can be woken later.
    static func rememberHost(for name: String, host: String) {
        guard !host.isEmpty else { return }
        var cache = userDefaults.dictionary(forKey: hostCacheKey) as? [String: String] ?? [:]
        guard cache[name] != host else { return }
        cache[name] = host
        userDefaults.set(cache, forKey: hostCacheKey)
    }

    /// Best known address for a device that is not currently advertised.
    ///
    /// Falls back to the Bonjour-style `<name>.local` hostname when the device
    /// has never been seen on this Mac - the case for a pin delivered by a
    /// configuration profile.
    static func wakeHost(for name: String) -> String {
        let cache = userDefaults.dictionary(forKey: hostCacheKey) as? [String: String] ?? [:]
        if let known = cache[name], !known.isEmpty {
            return known
        }
        let slug = name
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "'", with: "")
        return "\(slug).local"
    }
}
