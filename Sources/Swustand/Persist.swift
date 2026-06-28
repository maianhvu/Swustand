import Foundation

/// A pluggable backend for `@Persist` stores. Async so disk/network/Keychain I/O stays off
/// the main thread; the default is `UserDefaultsPersister`. Supply your own with
/// `@Persist(using: myPersister)`.
public protocol StatePersister: Sendable {
    func load(forKey key: String) async -> Data?
    func save(_ data: Data, forKey key: String) async
    func remove(forKey key: String) async
}

/// Default persister: stores each store's blob under its key in `UserDefaults`.
public struct UserDefaultsPersister: StatePersister {
    // UserDefaults is documented thread-safe but not Sendable-annotated.
    private nonisolated(unsafe) let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load(forKey key: String) async -> Data? { defaults.data(forKey: key) }
    public func save(_ data: Data, forKey key: String) async { defaults.set(data, forKey: key) }
    public func remove(forKey key: String) async { defaults.removeObject(forKey: key) }
}

/// Versioned wrapper persisted to disk: `v` is the store's schema version, `data` the encoded
/// (non-transient) state. On load, a version mismatch routes through `migrate` or is dropped.
public struct _PersistEnvelope: Codable, Sendable {
    public var v: Int
    public var data: Data
    public init(v: Int, data: Data) {
        self.v = v
        self.data = data
    }
}

// MARK: - Codegen helpers (called from `@Persist`-generated code; keep Foundation off the
// macro-expansion site)

/// Encode a state snapshot into a versioned envelope blob.
public func _swustandEncodeEnvelope<S: Encodable>(_ snapshot: S, version: Int) -> Data? {
    guard let payload = try? JSONEncoder().encode(snapshot) else { return nil }
    return try? JSONEncoder().encode(_PersistEnvelope(v: version, data: payload))
}

/// Unwrap an envelope: same version → its payload; otherwise route through `migrate` (which
/// returns nil to drop). `nil` overall ⇒ discard and keep defaults.
public func _swustandDecodePayload(_ raw: Data, version: Int, migrate: (Data, Int) -> Data?) -> Data? {
    guard let env = try? JSONDecoder().decode(_PersistEnvelope.self, from: raw) else { return nil }
    if env.v == version { return env.data }
    return migrate(env.data, env.v)
}

/// Decode a payload into the store type (used to copy restored values onto the live store).
public func _swustandDecode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
    try? JSONDecoder().decode(type, from: data)
}

/// Per-store persistence coordinator, retained by `StoreStorage` so it (and its change
/// subscription) lives exactly as long as the store's shared storage. Generated `@Persist`
/// code reads `persister`/`key`/`version` back through `_storage.persistence`.
public final class PersistenceBox: @unchecked Sendable {
    public let persister: any StatePersister
    public let key: String
    public let version: Int
    public var subscription: StoreSubscription?

    public init(persister: any StatePersister, key: String, version: Int) {
        self.persister = persister
        self.key = key
        self.version = version
    }
}
