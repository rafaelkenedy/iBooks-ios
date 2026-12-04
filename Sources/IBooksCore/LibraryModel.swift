import Foundation
import Observation

@MainActor
@Observable
public final class LibraryModel {
    public enum Event: String, Sendable {
        case discoveryShown, searchSubmitted, suggestionSelected, detailOpened, bookSaved, bookRemoved
    }

    public private(set) var saved: [Book] = []
    public private(set) var query: BookQuery = .recent
    public private(set) var isLoading = false
    public private(set) var isEditingLibrary = false
    public private(set) var discoveryError: String?
    public private(set) var libraryError: String?
    public private(set) var isLibraryReady = false
    public private(set) var didLoadDiscovery = false
    public private(set) var flags = FeatureFlags()
    public private(set) var suggestions = Suggestions.curated

    private var results: [Book] = []
    private var dismissed: Set<String> = []
    private var nextOffset: Int? = 0
    private var searchID = UUID()
    private var didLoadIntegrations = false

    private let catalog: any BookCatalog
    private let store: any ReadingListStore
    private let services: DiscoveryServices
    private let track: @MainActor (Event, String) -> Void
    private let bucket: Int

    public init(
        catalog: any BookCatalog, store: any ReadingListStore,
        services: DiscoveryServices = DiscoveryServices(flagsURL: nil, suggestionsURL: nil),
        bucket: Int = 99, track: @escaping @MainActor (Event, String) -> Void = { _, _ in }
    ) {
        self.catalog = catalog
        self.store = store
        self.services = services
        self.bucket = bucket
        self.track = track
    }

    public var discovered: [Book] {
        let hidden = dismissed.union(saved.map(\.id))
        return results.filter { !hidden.contains($0.id) }
    }

    public var canLoadMore: Bool { nextOffset != nil }
    public var alternateDiscovery: Bool { flags.usesAlternateDiscovery(bucket: bucket) }

    public func start() async {
        if !isLibraryReady { await loadLibrary() }
        if isLibraryReady && !didLoadDiscovery { await loadMore() }
    }

    public func loadIntegrations() async {
        guard !didLoadIntegrations else { return }
        let updatedFlags = try? await services.flags()
        guard !Task.isCancelled else { return }
        flags = updatedFlags ?? FeatureFlags()
        if flags.suggestionsEnabled, let response = try? await services.suggestions() {
            guard !Task.isCancelled else { return }
            suggestions = response
        }
        guard !Task.isCancelled else { return }
        didLoadIntegrations = true
        record(.discoveryShown)
    }

    public func search(_ query: BookQuery) async {
        guard isLibraryReady else { return }
        self.query = query
        if case .search = query { record(.searchSubmitted) }
        searchID = UUID()
        results = []
        dismissed = []
        didLoadDiscovery = false
        nextOffset = 0
        isLoading = false
        await loadMore()
    }

    public func loadMore() async {
        guard isLibraryReady, !isLoading, let initialOffset = nextOffset else { return }
        let currentSearchID = searchID
        let currentQuery = query
        isLoading = true
        discoveryError = nil
        defer {
            if currentSearchID == searchID { isLoading = false }
        }

        var offset = initialOffset
        do {
            // Continue past pages that contain only saved or duplicate volumes.
            for _ in 0..<3 {
                let visibleBefore = discovered.count
                let page = try await catalog.search(currentQuery, offset: offset)
                try Task.checkCancellation()
                guard currentSearchID == searchID else { return }
                var existing = Set(results.map(\.id))
                results += page.books.filter { existing.insert($0.id).inserted }
                nextOffset = page.nextOffset.flatMap { $0 > offset ? $0 : nil }
                didLoadDiscovery = true
                guard discovered.count == visibleBefore, let nextOffset else { return }
                offset = nextOffset
            }
        } catch {
            guard currentSearchID == searchID, !Task.isCancelled else { return }
            discoveryError = Self.message(for: error)
        }
    }

    public func dismiss(_ book: Book) { dismissed.insert(book.id) }
    public func isSaved(_ book: Book) -> Bool { saved.contains { $0.id == book.id } }

    public func save(_ book: Book) async {
        guard !isSaved(book) else { return }
        await editLibrary(event: .bookSaved) { try await $0.save(book) }
    }

    public func remove(_ book: Book) async {
        guard isSaved(book) else { return }
        await editLibrary(event: .bookRemoved) { try await $0.remove(id: book.id) }
    }

    public func detail(for book: Book) async throws -> Book {
        try await catalog.detail(id: book.id)
    }

    public func record(_ event: Event) { track(event, alternateDiscovery ? "alternate" : "control") }
    public func clearLibraryError() { libraryError = nil }

    private func loadLibrary() async {
        guard !isEditingLibrary else { return }
        isEditingLibrary = true
        libraryError = nil
        defer { isEditingLibrary = false }
        do {
            saved = try await store.load()
            isLibraryReady = true
        } catch {
            libraryError = "Não foi possível abrir sua lista de leitura."
        }
    }

    private func editLibrary(
        event: Event, operation: (any ReadingListStore) async throws -> [Book]
    ) async {
        guard isLibraryReady, !isEditingLibrary else { return }
        isEditingLibrary = true
        libraryError = nil
        defer { isEditingLibrary = false }
        do {
            saved = try await operation(store)
            record(event)
        } catch {
            libraryError = "Não foi possível atualizar sua lista de leitura."
        }
    }

    public static func message(for error: any Error) -> String {
        if let error = error as? ServiceError { return error.localizedDescription }
        return "Não foi possível conectar ao catálogo. Verifique sua conexão e tente novamente."
    }
}
