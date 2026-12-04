import Foundation

public struct FeatureFlags: Codable, Sendable {
    public var suggestions: Bool?
    public var alternateDiscoveryPercentage: Int?

    public init(suggestions: Bool? = true, alternateDiscoveryPercentage: Int? = 0) {
        self.suggestions = suggestions
        self.alternateDiscoveryPercentage = alternateDiscoveryPercentage
    }

    public var suggestionsEnabled: Bool { suggestions ?? true }

    public func usesAlternateDiscovery(bucket: Int) -> Bool {
        (0..<100).contains(bucket) && bucket < (alternateDiscoveryPercentage ?? 0)
    }
}

public struct Suggestions: Sendable {
    public let titles: [String]
    public let isAI: Bool

    public static let curated = Suggestions(
        titles: ["Torto Arado", "A Hora da Estrela", "O Alienista", "A Biblioteca da Meia-Noite"],
        isAI: false
    )

    public init(titles: [String], isAI: Bool) {
        self.titles = titles
        self.isAI = isAI
    }
}

public struct DiscoveryServices: Sendable {
    private struct SuggestionResponse: Decodable { let titles: [String] }

    private let client: RESTClient
    private let flagsURL: URL?
    private let suggestionsURL: URL?

    public init(client: RESTClient = RESTClient(), flagsURL: URL?, suggestionsURL: URL?) {
        self.client = client
        self.flagsURL = flagsURL
        self.suggestionsURL = suggestionsURL
    }

    public func flags() async throws -> FeatureFlags? {
        guard let flagsURL else { return nil }
        return try await client.get(FeatureFlags.self, from: flagsURL)
    }

    public func suggestions() async throws -> Suggestions {
        guard let suggestionsURL else { return .curated }
        let response = try await client.get(SuggestionResponse.self, from: suggestionsURL)
        let titles = response.titles.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)) }
        var seen = Set<String>()
        let unique = titles.filter { !$0.isEmpty && seen.insert($0).inserted }
        return unique.isEmpty ? .curated : Suggestions(titles: Array(unique.prefix(6)), isAI: true)
    }
}
