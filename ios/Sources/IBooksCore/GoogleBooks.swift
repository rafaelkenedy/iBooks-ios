import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ServiceError: LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case http(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidURL, .invalidResponse: "O serviço retornou uma resposta inválida."
        case .http(429): "O limite de consultas foi atingido. Tente novamente mais tarde."
        case .http(401), .http(403): "O serviço recusou a consulta. Tente novamente mais tarde."
        case .http(404): "Livro não encontrado."
        case .http: "O serviço está indisponível. Tente novamente."
        }
    }
}

public struct RESTClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private let transport: Transport

    public init(transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }) {
        self.transport = transport
    }

    public func data(for request: URLRequest) async throws -> Data {
        let (data, response) = try await transport(request)
        guard let response = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else { throw ServiceError.http(response.statusCode) }
        return data
    }

    public func get<Value: Decodable>(_ type: Value.Type, from url: URL) async throws -> Value {
        let data = try await data(for: URLRequest(url: url, timeoutInterval: 15))
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ServiceError.invalidResponse
        }
    }
}

public struct GoogleBooks: BookCatalog {
    private let client: RESTClient
    private let apiKey: String?
    private let pageSize = 20

    public init(client: RESTClient = RESTClient(), apiKey: String? = nil) {
        self.client = client
        self.apiKey = apiKey
    }

    public func search(_ query: BookQuery, offset: Int) async throws -> BookPage {
        let params = query.parameters + [
            URLQueryItem(name: "startIndex", value: String(offset)),
            URLQueryItem(name: "maxResults", value: String(pageSize)),
            URLQueryItem(name: "printType", value: "books")
        ]
        let response = try await client.get(PageDTO.self, from: makeURL(params: params))
        let items = response.items ?? []
        let next = offset + items.count
        let hasMore = !items.isEmpty && response.totalItems > next
        return BookPage(books: items.map(\.book), nextOffset: hasMore ? next : nil)
    }

    public func detail(id: String) async throws -> Book {
        try await client.get(VolumeDTO.self, from: makeURL(id: id)).book
    }

    private func makeURL(id: String? = nil, params: [URLQueryItem] = []) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.googleapis.com"
        components.path = "/books/v1/volumes"
        if let id {
            let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            guard !id.isEmpty, let encoded = id.addingPercentEncoding(withAllowedCharacters: safe) else {
                throw ServiceError.invalidURL
            }
            components.percentEncodedPath += "/" + encoded
        }
        var parameters = params
        if let apiKey, !apiKey.isEmpty {
            parameters.append(URLQueryItem(name: "key", value: apiKey))
        }
        // Form decoders interpret a literal plus sign as a space.
        components.queryItems = parameters.isEmpty ? nil : parameters
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw ServiceError.invalidURL }
        return url
    }
}

private struct PageDTO: Decodable {
    let totalItems: Int
    let items: [VolumeDTO]?
}

private struct VolumeDTO: Decodable {
    struct Info: Decodable {
        struct Images: Decodable {
            let thumbnail: String?
            let smallThumbnail: String?
        }

        let title: String?
        let authors: [String]?
        let publisher: String?
        let publishedDate: String?
        let pageCount: Int?
        let imageLinks: Images?
        let description: String?
        let averageRating: Double?
        let ratingsCount: Int?
        let categories: [String]?
    }

    struct Sale: Decodable { let buyLink: String? }

    let id: String
    let volumeInfo: Info
    let saleInfo: Sale?

    var book: Book {
        var storefront = URLComponents()
        storefront.scheme = "https"
        storefront.host = "play.google.com"
        storefront.path = "/store/books/details"
        storefront.queryItems = [URLQueryItem(name: "id", value: id)]
        let info = volumeInfo
        return Book(
            id: id, title: info.title ?? "Título desconhecido", authors: info.authors ?? [],
            publisher: info.publisher, publishedDate: info.publishedDate, pages: info.pageCount,
            coverURL: Self.httpsURL(info.imageLinks?.thumbnail ?? info.imageLinks?.smallThumbnail),
            summary: info.description, rating: info.averageRating, ratingCount: info.ratingsCount,
            categories: info.categories ?? [], storeURL: Self.httpsURL(saleInfo?.buyLink) ?? storefront.url
        )
    }

    private static func httpsURL(_ value: String?) -> URL? {
        guard let value, var url = URLComponents(string: value),
              url.scheme == "https" || url.scheme == "http", url.host != nil else { return nil }
        url.scheme = "https"
        return url.url
    }
}
