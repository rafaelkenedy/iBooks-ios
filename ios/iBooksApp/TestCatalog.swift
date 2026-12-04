#if DEBUG
import Foundation
import IBooksCore

struct TestCatalog: BookCatalog {
    static let sample = Book(id: "torto-arado", title: "Torto Arado", authors: ["Itamar Vieira Junior"],
                             publisher: "Todavia", publishedDate: "2019", pages: 264,
                             summary: "Duas irmãs crescem no sertão baiano.", rating: 4.5,
                             ratingCount: 12, categories: ["Ficção"])
    static let second = Book(id: "hora-estrela", title: "A Hora da Estrela", authors: ["Clarice Lispector"])

    @MainActor
    static var launchFixture: LibraryModel? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let marker = arguments.firstIndex(of: "--ui-fixture"),
              arguments.indices.contains(marker + 1) else { return nil }
        let file = URL.temporaryDirectory.appending(path: arguments[marker + 1]).appending(path: "books.json")
        return LibraryModel(catalog: TestCatalog(), store: JSONReadingList(file: file))
    }

    func search(_ query: BookQuery, offset: Int) async throws -> BookPage {
        let books = [Self.sample, Self.second]
        if case .search(let term) = query {
            return BookPage(
                books: books.filter {
                    $0.title.localizedStandardContains(term) || $0.authorLine.localizedStandardContains(term)
                },
                nextOffset: nil
            )
        }
        return BookPage(books: books, nextOffset: nil)
    }

    func detail(id: String) async throws -> Book {
        id == Self.sample.id ? Self.sample : Self.second
    }
}
#endif
