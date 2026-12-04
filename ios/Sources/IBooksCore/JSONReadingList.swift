import Foundation

public actor JSONReadingList: ReadingListStore {
    private let file: URL
    private var cached: [Book]?

    public init(file: URL) {
        self.file = file
    }

    public func load() throws -> [Book] {
        if let cached { return cached }
        do {
            let books = try JSONDecoder().decode([Book].self, from: Data(contentsOf: file))
            cached = books
            return books
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            cached = []
            return []
        }
    }

    public func save(_ book: Book) throws -> [Book] {
        var books = try load()
        if let index = books.firstIndex(where: { $0.id == book.id }) {
            books[index] = book
        } else {
            books.insert(book, at: 0)
        }
        return try commit(books)
    }

    public func remove(id: String) throws -> [Book] {
        try commit(load().filter { $0.id != id })
    }

    private func commit(_ books: [Book]) throws -> [Book] {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(books).write(to: file, options: .atomic)
        cached = books
        return books
    }
}
