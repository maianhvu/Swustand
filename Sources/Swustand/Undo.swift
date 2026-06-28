import Foundation

public final class UndoBox: @unchecked Sendable {
    private let lock = NSLock()
    let limits: [String: Int?]
    let storeLimit: Int?
    var trackedKeys: Set<String>
    private var past: [[String: Any]] = []
    private var future: [[String: Any]] = []
    private var applying = false

    public init(limits: [String: Int?], storeLimit: Int?, trackedKeys: Set<String>) {
        self.limits = limits
        self.storeLimit = storeLimit
        self.trackedKeys = trackedKeys
    }

    func recordCommit(_ changed: Set<String>, _ beforeValues: [String: Any]) {
        lock.withLock {
            if applying { return }
            let keys = changed.intersection(trackedKeys)
            guard !keys.isEmpty else { return }
            var delta: [String: Any] = [:]
            for key in keys {
                if let value = beforeValues[key] {
                    delta[key] = value
                }
            }
            guard !delta.isEmpty else { return }
            past.append(delta)
            future.removeAll()
            if let storeLimit, past.count > storeLimit {
                past.removeFirst(past.count - storeLimit)
            }
            for (key, limit) in limits {
                if let limit, limit > 0 {
                    trimField(key, to: limit)
                }
            }
        }
    }

    public func undo(_ storage: StoreStorage) {
        let delta: [String: Any]? = lock.withLock {
            guard let last = past.popLast() else { return nil }
            future.append(storage.rawValues(for: Set(last.keys)))
            return last
        }
        guard let delta else { return }
        apply(delta, storage)
    }

    public func redo(_ storage: StoreStorage) {
        let delta: [String: Any]? = lock.withLock {
            guard let last = future.popLast() else { return nil }
            past.append(storage.rawValues(for: Set(last.keys)))
            return last
        }
        guard let delta else { return }
        apply(delta, storage)
    }

    private func apply(_ delta: [String: Any], _ storage: StoreStorage) {
        lock.withLock { applying = true }
        storage.transaction {
            for (key, value) in delta {
                storage.write(key, value)
            }
        }
        lock.withLock { applying = false }
    }

    public var canUndo: Bool { lock.withLock { !past.isEmpty } }
    public var canRedo: Bool { lock.withLock { !future.isEmpty } }

    public func clear() {
        lock.withLock {
            past.removeAll()
            future.removeAll()
        }
    }

    private func trimField(_ key: String, to limit: Int) {
        var seenFromEnd = 0
        for index in stride(from: past.count - 1, through: 0, by: -1) {
            if past[index][key] != nil {
                seenFromEnd += 1
                if seenFromEnd > limit {
                    past[index].removeValue(forKey: key)
                }
            }
        }
    }
}
