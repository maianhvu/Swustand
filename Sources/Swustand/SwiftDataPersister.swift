#if canImport(SwiftData)
import Foundation
import SwiftData

/// SwiftData-backed blob row: one persisted store per unique key.
@Model
final class _SwustandPersistedBlob {
    @Attribute(.unique) var key: String
    var data: Data
    init(key: String, data: Data) {
        self.key = key
        self.data = data
    }
}

/// A `StatePersister` that stores each store's blob in SwiftData. An `actor`, so all
/// `ModelContext` access stays isolated and off the main thread.
public actor SwiftDataPersister: StatePersister {
    private let container: ModelContainer
    private var _context: ModelContext?
    private var context: ModelContext {
        if let c = _context { return c }
        let c = ModelContext(container)
        _context = c
        return c
    }

    public init(container: ModelContainer) {
        self.container = container
    }

    /// Convenience container for the blob model. `inMemory` is handy for tests.
    public init(inMemory: Bool = false) throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        self.container = try ModelContainer(for: _SwustandPersistedBlob.self, configurations: config)
    }

    public func load(forKey key: String) async -> Data? {
        let descriptor = FetchDescriptor<_SwustandPersistedBlob>(predicate: #Predicate { $0.key == key })
        return try? context.fetch(descriptor).first?.data
    }

    public func save(_ data: Data, forKey key: String) async {
        let descriptor = FetchDescriptor<_SwustandPersistedBlob>(predicate: #Predicate { $0.key == key })
        if let existing = try? context.fetch(descriptor).first {
            existing.data = data
        } else {
            context.insert(_SwustandPersistedBlob(key: key, data: data))
        }
        try? context.save()
    }

    public func remove(forKey key: String) async {
        let descriptor = FetchDescriptor<_SwustandPersistedBlob>(predicate: #Predicate { $0.key == key })
        guard let existing = try? context.fetch(descriptor).first else { return }
        context.delete(existing)
        try? context.save()
    }
}
#endif
