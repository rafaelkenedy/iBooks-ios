import IBooksCore
import SwiftUI

@main
@MainActor
struct IBooksApp: App {
    @State private var library: LibraryModel

    init() {
        let configuration = AppConfiguration()
        #if DEBUG
        if let fixture = TestCatalog.launchFixture {
            _library = State(initialValue: fixture)
            return
        }
        #endif
        let telemetry = Telemetry(endpoint: configuration.telemetryURL)
        let folder = URL.applicationSupportDirectory.appending(path: "iBooks", directoryHint: .isDirectory)
        let defaults = UserDefaults.standard
        let bucketKey = "discoveryExperimentBucket"
        let bucket = defaults.object(forKey: bucketKey) as? Int ?? Int.random(in: 0..<100)
        defaults.set(bucket, forKey: bucketKey)
        _library = State(initialValue: LibraryModel(
            catalog: GoogleBooks(apiKey: configuration.booksKey),
            store: JSONReadingList(file: folder.appending(path: "reading-list.json")),
            services: DiscoveryServices(flagsURL: configuration.flagsURL, suggestionsURL: configuration.suggestionsURL),
            bucket: bucket, track: { event, variant in telemetry.record(event.rawValue, variant: variant) }
        ))
    }

    var body: some Scene {
        WindowGroup {
            LibraryTabs(library: library)
                .tint(Color("AccentColor"))
        }
    }
}

private struct AppConfiguration {
    var booksKey: String? { value("GoogleBooksKey") }
    var flagsURL: URL? { endpoint("FlagsEndpoint") }
    var suggestionsURL: URL? { endpoint("SuggestionsEndpoint") }
    var telemetryURL: URL? { endpoint("TelemetryEndpoint") }

    private func value(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty, !value.hasPrefix("$(") else { return nil }
        return value
    }

    private func endpoint(_ key: String) -> URL? {
        guard let value = value(key), let url = URL(string: value),
              url.scheme == "https", url.host != nil else { return nil }
        return url
    }
}
