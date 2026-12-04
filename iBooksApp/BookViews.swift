import IBooksCore
import SwiftUI

struct BookCover: View {
    let url: URL?
    let width: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle()
                    .fill(Color("AccentColor").opacity(0.13))
                    .overlay {
                        Image(systemName: "book.closed")
                            .font(.system(size: width * 0.30))
                            .foregroundStyle(Color("AccentColor"))
                    }
            }
        }
        .frame(width: width, height: width * 1.48)
        .clipShape(.rect(cornerRadius: width * 0.11))
        .accessibilityHidden(true)
    }
}

struct BookRow: View {
    let book: Book

    var body: some View {
        HStack(spacing: 14) {
            BookCover(url: book.coverURL, width: 48)
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title).font(.headline)
                Text(book.authorLine).font(.subheadline).foregroundStyle(.secondary)
                if let rating = book.rating {
                    Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Avaliação \(rating.formatted()) de 5")
                }
            }
        }
        .padding(.vertical, 5)
    }
}

@MainActor
struct BookDetail: View {
    let initial: Book
    let library: LibraryModel
    @State private var detail: Book?
    @State private var error: String?
    @State private var retry = 0

    private var book: Book { detail ?? initial }
    private var saved: Bool { library.isSaved(book) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                HStack {
                    Button {
                        Task { await library.save(book) }
                    } label: {
                        Label(saved ? "Salvo em Quero Ler" : "Quero Ler",
                              systemImage: saved ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(saved || !library.isLibraryReady || library.isEditingLibrary)
                    .accessibilityIdentifier("save-book")
                    if let url = book.storeURL {
                        Link(destination: url) { Label("Abrir na loja", systemImage: "arrow.up.right") }
                            .buttonStyle(.bordered)
                    }
                }
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                        Button("Atualizar detalhes") { retry += 1 }
                    }
                }
                metadata
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sinopse").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(book.summary.map(Self.plainText).flatMap { $0.isEmpty ? nil : $0 }
                         ?? "Sinopse indisponível.")
                        .textSelection(.enabled)
                }
            }
            .padding(20)
            .frame(maxWidth: 660, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Detalhes")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: retry) {
            if retry == 0 { library.record(.detailOpened) }
            error = nil
            do {
                detail = try await library.detail(for: initial)
            } catch {
                if !Task.isCancelled { self.error = LibraryModel.message(for: error) }
            }
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 18) {
                BookCover(url: book.coverURL, width: 96)
                byline.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 14) {
                BookCover(url: book.coverURL, width: 96)
                byline
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color("AccentColor").opacity(0.11), in: RoundedRectangle(cornerRadius: 20))
    }

    private var byline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(book.title)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("detail-title")
            Text(book.authorLine).font(.headline).foregroundStyle(.secondary)
            if let rating = book.rating {
                Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                    .accessibilityLabel("Avaliação \(rating.formatted()) de 5")
                if let count = book.ratingCount, count > 0 {
                    Text("\(count) avaliações").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let publisher = book.publisher { Label(publisher, systemImage: "building.2") }
            if let date = book.publishedDate { Label(date, systemImage: "calendar") }
            if let pages = book.pages, pages > 0 { Label("\(pages) páginas", systemImage: "book") }
            if !book.categories.isEmpty {
                Label(book.categories.joined(separator: " · "), systemImage: "tag")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private static func plainText(_ html: String) -> String {
        let text = html
            .replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</li>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let entities = [("&nbsp;", " "), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
                        ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
        return entities.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
