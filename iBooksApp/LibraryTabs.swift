import IBooksCore
import SwiftUI

@MainActor
struct LibraryTabs: View {
    let library: LibraryModel
    @State private var tab: Tab = .discover

    private enum Tab { case discover, saved }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                DiscoverView(library: library)
                    .navigationDestination(for: BookRoute.self) { BookDetail(initial: $0.book, library: library) }
            }
            .tabItem { Label("Descobrir", systemImage: "safari") }
            .tag(Tab.discover)

            NavigationStack {
                ReadingListView(library: library)
                    .navigationDestination(for: BookRoute.self) { BookDetail(initial: $0.book, library: library) }
            }
            .tabItem { Label("Quero Ler", systemImage: "bookmark") }
            .tag(Tab.saved)
        }
        .task { await library.start() }
        .task { await library.loadIntegrations() }
        .alert("Quero Ler", isPresented: Binding(
            get: { library.libraryError != nil },
            set: { if !$0 { library.clearLibraryError() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.libraryError ?? "")
        }
    }
}

struct BookRoute: Hashable {
    let book: Book

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.book.id == rhs.book.id }
    func hash(into hasher: inout Hasher) { hasher.combine(book.id) }
}

@MainActor
private struct DiscoverView: View {
    let library: LibraryModel
    @State private var text = ""
    @State private var submitted: Submission?

    private struct Submission: Identifiable {
        let id = UUID()
        let query: BookQuery
    }

    private let genres: [(name: String, subject: String)] = [
        ("Ficção", "Fiction"), ("Fantasia", "Fantasy"), ("Romance", "Romance"),
        ("Mistério", "Mystery"), ("História", "History"), ("Ciência", "Science"),
        ("Biografia", "Biography")
    ]

    var body: some View {
        List {
            Section {
                discoveryControls
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 12, trailing: 0))
            }
            Section(resultsTitle) {
                ForEach(library.discovered) { book in
                    NavigationLink(value: BookRoute(book: book)) { BookRow(book: book) }
                        .accessibilityIdentifier("discover-\(book.id)")
                        .swipeActions(edge: .leading) {
                            Button { Task { await library.save(book) } } label: {
                                Label("Salvar em Quero Ler", systemImage: "bookmark.fill")
                            }
                            .tint(Color("AccentColor"))
                            .disabled(library.isEditingLibrary)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { library.dismiss(book) } label: {
                                Label("Descartar", systemImage: "xmark")
                            }
                        }
                        .accessibilityAction(named: Text("Salvar em Quero Ler")) {
                            Task { await library.save(book) }
                        }
                        .accessibilityAction(named: Text("Descartar")) { library.dismiss(book) }
                }
                loadingAndPagination
            }
        }
        .navigationTitle("Descobrir")
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Título, autor ou ISBN")
        .onSubmit(of: .search) { submit(text) }
        .refreshable {
            if library.isLibraryReady {
                await library.search(library.query)
            } else {
                await library.start()
            }
        }
        .task(id: submitted?.id) {
            if let submitted { await library.search(submitted.query) }
        }
    }

    private var resultsTitle: String {
        switch library.query {
        case .recent: "Lançamentos"
        case .search: "Resultados"
        case .genre(let subject): genres.first { $0.subject == subject }?.name ?? "Livros por gênero"
        }
    }

    private var discoveryControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            if library.alternateDiscovery {
                genrePicker
                suggestions
            } else {
                suggestions
                genrePicker
            }
        }
    }

    @ViewBuilder
    private var suggestions: some View {
        if library.flags.suggestionsEnabled {
            VStack(alignment: .leading, spacing: 12) {
                Label(library.suggestions.isAI ? "Sugestões com Gemini" : "Sugestões de leitura",
                      systemImage: library.suggestions.isAI ? "sparkles" : "book.closed")
                    .font(.headline)
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(library.suggestions.titles, id: \.self) { title in
                            Button(title) {
                                library.record(.suggestionSelected)
                                text = title
                                submit(title)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color("AccentColor").opacity(0.11), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var genrePicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                genreButton("Todos", query: .recent)
                ForEach(genres, id: \.subject) { genre in
                    genreButton(genre.name, query: .genre(genre.subject))
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func genreButton(_ label: String, query: BookQuery) -> some View {
        Button {
            text = ""
            submitted = Submission(query: query)
        } label: {
            Text(label)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(
                    Color("AccentColor").opacity(library.query == query ? 0.17 : 0.05),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(library.query == query ? .isSelected : [])
    }

    @ViewBuilder
    private var loadingAndPagination: some View {
        if library.isLoading || library.isEditingLibrary && !library.isLibraryReady {
            ProgressView("Carregando livros")
        } else if !library.isLibraryReady {
            Button("Tentar abrir a lista novamente") { Task { await library.start() } }
        } else if let error = library.discoveryError {
            VStack(alignment: .leading, spacing: 10) {
                Label(error, systemImage: "exclamationmark.circle")
                Button("Tentar novamente") { Task { await library.loadMore() } }
            }
        } else {
            if library.didLoadDiscovery && library.discovered.isEmpty {
                ContentUnavailableView("Nenhum livro para mostrar", systemImage: "books.vertical",
                                       description: Text("Experimente outra busca ou gênero."))
            }
            if library.canLoadMore {
                Button("Carregar mais livros") { Task { await library.loadMore() } }
                    .accessibilityIdentifier("load-more")
            }
        }
    }

    private func submit(_ value: String) {
        let query = value.trimmingCharacters(in: .whitespacesAndNewlines)
        submitted = Submission(query: query.isEmpty ? .recent : .search(query))
    }
}

@MainActor
private struct ReadingListView: View {
    let library: LibraryModel

    var body: some View {
        Group {
            if !library.isLibraryReady {
                if library.isEditingLibrary {
                    ProgressView("Abrindo sua lista")
                } else {
                    ContentUnavailableView {
                        Label("Lista indisponível", systemImage: "exclamationmark.circle")
                    } description: {
                        Text("Tente abrir sua lista novamente.")
                    } actions: {
                        Button("Tentar novamente") { Task { await library.start() } }
                    }
                }
            } else if library.saved.isEmpty {
                ContentUnavailableView("Sua lista está vazia", systemImage: "bookmark",
                                       description: Text("Salve livros de Descobrir para encontrá-los aqui."))
            } else {
                List(library.saved) { book in
                    NavigationLink(value: BookRoute(book: book)) { BookRow(book: book) }
                        .accessibilityIdentifier("saved-\(book.id)")
                        .swipeActions {
                            Button(role: .destructive) { Task { await library.remove(book) } } label: {
                                Label("Remover", systemImage: "trash")
                            }
                            .disabled(library.isEditingLibrary)
                        }
                        .accessibilityAction(named: Text("Remover de Quero Ler")) {
                            Task { await library.remove(book) }
                        }
                }
            }
        }
        .navigationTitle("Quero Ler")
    }
}

