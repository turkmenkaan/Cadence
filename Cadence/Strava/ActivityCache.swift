import Foundation

/// Activities saved on the phone, so the list shows straight away on launch and each
/// activity's splits are fetched from Strava only once.
struct ActivityCache {
    let directory: URL

    static let standard = ActivityCache(directory: URL.applicationSupportDirectory.appending(path: "Strava"))

    private var listURL: URL { directory.appending(path: "activities.json") }
    private var detailsURL: URL { directory.appending(path: "details.json") }

    func loadList() -> [Activity]? { read(listURL) }
    func saveList(_ activities: [Activity]) { write(activities, to: listURL) }

    func loadDetails() -> [Activity] { read(detailsURL) ?? [] }
    func saveDetails(_ activities: [Activity]) { write(activities, to: detailsURL) }

    /// Deletes everything saved from Strava.
    func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func read(_ url: URL) -> [Activity]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Activity.decoder.decode([Activity].self, from: data)
    }

    private func write(_ activities: [Activity], to url: URL) {
        guard let data = try? Activity.encoder.encode(activities) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
