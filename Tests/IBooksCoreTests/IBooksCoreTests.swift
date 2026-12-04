import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import IBooksCore

private let sample = Book(id: "saved", title: "Torto Arado")
private let other = Book(id: "fresh", title: "A Hora da Estrela")

private struct FixtureCatalog: BookCatalog {
    let pages: [Int: BookPage]

    func search(_ query: BookQuery, offset: Int) async throws -> BookPage {
        pages[offset] ?? BookPage(books: [], nextOffset: nil)
    }

    func detail(id: String) async throws -> Book { sample }
}

private func tempFile() -> URL {
    URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "list.json")
}

@Test func librarySurvivesReopeningAndConcurrentWrites() async throws {
    let file = tempFile()
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let store = JSONReadingList(file: file)
    #expect(try await store.load().isEmpty)

    async let saved = store.save(sample)
    async let fresh = store.save(other)
    _ = try await (saved, fresh)

    let reopened = JSONReadingList(file: file)
    #expect(Set(try await reopened.load().map(\.id)) == [sample.id, other.id])
    #expect(try await reopened.remove(id: sample.id) == [other])
    let reloaded = JSONReadingList(file: file)
    #expect(try await reloaded.load() == [other])
}

@Test @MainActor func discoverySkipsSavedPagesAndDeduplicates() async throws {
    let file = tempFile()
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let store = JSONReadingList(file: file)
    _ = try await store.save(sample)
    let catalog = FixtureCatalog(pages: [
        0: BookPage(books: [sample], nextOffset: 1),
        1: BookPage(books: [other, other], nextOffset: nil)
    ])
    let model = LibraryModel(catalog: catalog, store: store)
    await model.start()
    #expect(model.saved == [sample])
    #expect(model.discovered == [other])
    #expect(!model.canLoadMore)
    await model.save(other)
    #expect(model.isSaved(other))
    #expect(model.discovered.isEmpty)
    await model.remove(other)
    #expect(model.discovered == [other])
    model.dismiss(other)
    #expect(model.discovered.isEmpty)
}

private actor RacingCatalog: BookCatalog {
    private var first: CheckedContinuation<BookPage, Never>?
    private var waiting: CheckedContinuation<Void, Never>?

    func search(_ query: BookQuery, offset: Int) async throws -> BookPage {
        if query == .recent {
            return await withCheckedContinuation { first = $0; waiting?.resume(); waiting = nil }
        }
        return BookPage(books: [other], nextOffset: nil)
    }

    func waitForFirstRequest() async {
        if first == nil { await withCheckedContinuation { waiting = $0 } }
    }

    func finishFirstRequest() {
        first?.resume(returning: BookPage(books: [sample], nextOffset: nil))
        first = nil
    }

    func detail(id: String) async throws -> Book { other }
}

@Test @MainActor func olderSearchCannotReplaceNewResults() async {
    let catalog = RacingCatalog()
    let model = LibraryModel(catalog: catalog, store: JSONReadingList(file: tempFile()))
    let startup = Task { await model.start() }
    await catalog.waitForFirstRequest()
    await model.search(.search("Clarice"))
    await catalog.finishFirstRequest()
    await startup.value
    #expect(model.discovered == [other])
    #expect(!model.isLoading)
}

@Test func isbnQueryAndGoogleBooksDecoding() async throws {
    let client = RESTClient { request in
        let url = try #require(request.url)
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(query?.first { $0.name == "q" }?.value == "isbn:9788535926169")
        #expect(query?.first { $0.name == "startIndex" }?.value == "20")
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let data = Data("""
        {"totalItems":22,"items":[{"id":"one","volumeInfo":{"title":"Livro","authors":["Autora"],
        "imageLinks":{"thumbnail":"http://books.google.com/cover.png"}}}]}
        """.utf8)
        return (data, response)
    }
    let page = try await GoogleBooks(client: client).search(.search("978-85-359-2616-9"), offset: 20)
    #expect(page.nextOffset == 21)
    #expect(page.books.first?.authorLine == "Autora")
    #expect(page.books.first?.coverURL?.scheme == "https")
    #expect(page.books.first?.storeURL?.host == "play.google.com")
}

@Test func rateLimitingIsReported() async throws {
    let client = RESTClient { request in
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: nil))
        return (Data(), response)
    }
    do {
        _ = try await GoogleBooks(client: client).search(.recent, offset: 0)
        Issue.record("HTTP 429 deveria resultar em erro.")
    } catch ServiceError.http(let status) {
        #expect(status == 429)
    }
}

@Test func remoteFlagsAndSuggestionsAreDecoded() async throws {
    let endpoint = try #require(URL(string: "https://example.com"))
    let client = RESTClient { request in
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let body = url.lastPathComponent == "flags"
            ? #"{"suggestions":true,"alternateDiscoveryPercentage":20}"#
            : #"{"titles":[" Torto Arado ","","Torto Arado","A Hora da Estrela"]}"#
        return (Data(body.utf8), response)
    }
    let services = DiscoveryServices(client: client, flagsURL: endpoint.appending(path: "flags"),
                                     suggestionsURL: endpoint.appending(path: "suggestions"))
    let flags = try #require(try await services.flags())
    #expect(flags.suggestionsEnabled)
    #expect(flags.usesAlternateDiscovery(bucket: 19))
    #expect(!flags.usesAlternateDiscovery(bucket: 20))
    let suggestions = try await services.suggestions()
    #expect(suggestions.isAI)
    #expect(suggestions.titles == ["Torto Arado", "A Hora da Estrela"])
}
