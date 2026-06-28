import Testing
import Foundation
@testable import Swustand

/// In-memory async persister shared across the persistence suites.
actor InMemoryPersister: StatePersister {
    private var store: [String: Data] = [:]
    func load(forKey key: String) async -> Data? { store[key] }
    func save(_ data: Data, forKey key: String) async { store[key] = data }
    func remove(forKey key: String) async { store[key] = nil }

    /// Test-only synchronous peek.
    func raw(_ key: String) -> Data? { store[key] }
    func seed(_ data: Data, forKey key: String) { store[key] = data }
}

@Suite struct PersistRuntime {
    @Test func customPersisterRoundTrips() async {
        let p = InMemoryPersister()
        let data = Data("hello".utf8)
        await p.save(data, forKey: "k")
        #expect(await p.load(forKey: "k") == data)
        await p.remove(forKey: "k")
        #expect(await p.load(forKey: "k") == nil)
    }

    @Test func userDefaultsPersisterRoundTrips() async {
        let suite = UserDefaults(suiteName: "SwustandTest.\(UUID().uuidString)")!
        let p = UserDefaultsPersister(defaults: suite)
        let data = Data([1, 2, 3])
        await p.save(data, forKey: "k")
        #expect(await p.load(forKey: "k") == data)
        await p.remove(forKey: "k")
        #expect(await p.load(forKey: "k") == nil)
    }

    @Test func envelopeCarriesVersionAndPayload() throws {
        let env = _PersistEnvelope(v: 3, data: Data("x".utf8))
        let round = try JSONDecoder().decode(_PersistEnvelope.self, from: JSONEncoder().encode(env))
        #expect(round.v == 3)
        #expect(round.data == Data("x".utf8))
    }
}
