import Foundation

@MainActor
extension BibleStatsStore {
    /// Identifies this install, shown in Settings › iCloud for diagnosing sync. Older
    /// versions filed reading and prayer time under it.
    ///
    /// Settings come back with a backup, so a phone set up from another's backup would
    /// arrive with the same ID. The vendor ID differs on every device, so when it no longer
    /// matches the one saved with the ID, this is a different device and gets an ID of its own.
    var installationID: String {
        let defaults = Defaults.provider
        let vendor = SyncStorage.vendorIdentifier()
        if let stored = defaults.string(forKey: AppStorageKey.statsInstallationID) {
            let storedVendor = defaults.string(forKey: AppStorageKey.statsInstallationVendorID)
            let isRestoredCopy = vendor != nil && storedVendor != nil && storedVendor != vendor
            if !isRestoredCopy {
                // Installs from before the check learn their vendor ID now.
                if storedVendor == nil, let vendor {
                    defaults.set(vendor, forKey: AppStorageKey.statsInstallationVendorID)
                }
                return stored
            }
        }
        let value = UUID().uuidString
        defaults.set(value, forKey: AppStorageKey.statsInstallationID)
        if let vendor {
            defaults.set(vendor, forKey: AppStorageKey.statsInstallationVendorID)
        }
        return value
    }
}
