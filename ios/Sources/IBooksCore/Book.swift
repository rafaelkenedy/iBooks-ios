import Foundation

public struct Book: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let authors: [String]
    public let publisher: String?
    public let publishedDate: String?
    public let pages: Int?
    public let coverURL: URL?
    public let summary: String?
    public let rating: Double?
    public let ratingCount: Int?
    public let categories: [String]
    public let storeURL: URL?

    public init(
        id: String, title: String, authors: [String] = [], publisher: String? = nil,
        publishedDate: String? = nil, pages: Int? = nil, coverURL: URL? = nil,
        summary: String? = nil, rating: Double? = nil, ratingCount: Int? = nil,
        categories: [String] = [], storeURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.authors = authors
        self.publisher = publisher
        self.publishedDate = publishedDate
        self.pages = pages
        self.coverURL = coverURL
        self.summary = summary
        self.rating = rating
        self.ratingCount = ratingCount
        self.categories = categories
        self.storeURL = storeURL
    }

    public var authorLine: String {
        authors.isEmpty ? "Autor desconhecido" : authors.joined(separator: ", ")
    }
}

public enum BookQuery: Equatable, Sendable {
    case recent
    case search(String)
    case genre(String)

    var parameters: [URLQueryItem] {
        switch self {
        case .recent:
            [URLQueryItem(name: "q", value: "*"), URLQueryItem(name: "orderBy", value: "newest")]
        case .genre(let genre):
            [URLQueryItem(name: "q", value: "subject:\"" + genre + "\"")]
        case .search(let text):
            [URLQueryItem(name: "q", value: Self.searchTerm(text))]
        }
    }

    private static func searchTerm(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let compact = text.replacingOccurrences(of: #"[-\s]"#, with: "", options: .regularExpression)
        if compact.range(of: #"^([0-9]{9}[0-9Xx]|[0-9]{13})$"#, options: .regularExpression) != nil {
            return "isbn:" + compact.uppercased()
        }
        return text
    }
}

public struct BookPage: Sendable {
    public let books: [Book]
    public let nextOffset: Int?

    public init(books: [Book], nextOffset: Int?) {
        self.books = books
        self.nextOffset = nextOffset
    }
}

public protocol BookCatalog: Sendable {
    func search(_ query: BookQuery, offset: Int) async throws -> BookPage
    func detail(id: String) async throws -> Book
}

public protocol ReadingListStore: Sendable {
    func load() async throws -> [Book]
    func save(_ book: Book) async throws -> [Book]
    func remove(id: String) async throws -> [Book]
}
