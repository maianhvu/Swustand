import Foundation

public struct ActionContext: Sendable {
    public let action: String?
    public let file: String?
    public let function: String?
    public let line: Int?

    public init(action: String?, file: String?, function: String?, line: Int?) {
        self.action = action
        self.file = file
        self.function = function
        self.line = line
    }
}

/// The reference-backed, lock-protected storage every `@Store` instance owns.
///
/// State values live in a `[String: Any]` keyed by property name. All access is guarded
/// by a single recursive lock, so reads/writes are safe from any thread and an action's
/// whole body (run inside `transaction`) is atomic — even compound `count += 1` mutations.
/// Change notifications are coalesced per transaction and delivered on the main thread.
public final class StoreStorage: @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var values: [String: Any] = [:]
    private var subscribers: [UUID: Subscriber] = [:]
    private var transactionDepth = 0
    private var pendingChanges: Set<String> = []
    private var pendingBeforeValues: [String: Any] = [:]
    private var pendingAction: ActionContext?

    /// Persistence coordinator for `@Persist` stores; retained here so it and its change
    /// subscription live as long as this (shared) storage. `nil` for non-persisted stores.
    public var persistence: PersistenceBox?

    /// Undo coordinator for `@Undoable` stores.
    public var undo: UndoBox?

    /// Logging coordinator for `@Log` stores.
    public var logger: LogBox?

    private struct Subscriber {
        let keys: Set<String>?           // nil ⇒ any change
        let callback: @Sendable () -> Void
    }

    public init() {}

    // MARK: Init-accessor seeding (single-threaded, pre-publish — no lock/notify)

    public func initialize(_ key: String, _ value: Any) {
        values[key] = value
    }

    // MARK: Reads / writes

    public func read<T>(_ key: String) -> T {
        lock.withLock { values[key] as! T }
    }

    public func write(_ key: String, _ value: Any) {
        let toFire: [@Sendable () -> Void] = lock.withLock {
            captureBeforeValue(for: key)
            values[key] = value
            if transactionDepth > 0 {
                pendingChanges.insert(key)
                return []
            }
            let changed: Set<String> = [key]
            if !changed.isEmpty {
                didCommit(nil, changed)
            }
            return subscribers(for: changed)
        }
        deliver(toFire)
    }

    /// Runs `body` while holding the lock so the entire action is atomic; coalesces all
    /// changes made inside into a single notification fired after the outermost transaction.
    public func transaction<R>(_ body: () -> R) -> R {
        commitTransaction(action: nil, body)
    }

    /// Like `transaction`, but records action metadata for `@Log` stores.
    public func transaction<R>(
        action: String,
        file: String,
        function: String,
        line: Int,
        _ body: () -> R
    ) -> R {
        commitTransaction(
            action: ActionContext(action: action, file: file, function: function, line: line),
            body
        )
    }

    private func commitTransaction<R>(action: ActionContext?, _ body: () -> R) -> R {
        lock.lock()
        if transactionDepth == 0, let action {
            pendingAction = action
        }
        transactionDepth += 1
        let result = body()
        transactionDepth -= 1
        let toFire: [@Sendable () -> Void]
        if transactionDepth == 0 {
            let changed = pendingChanges
            pendingChanges = []
            if !changed.isEmpty {
                didCommit(pendingAction, changed)
            }
            pendingAction = nil
            toFire = subscribers(for: changed)
        } else {
            toFire = []
        }
        lock.unlock()
        deliver(toFire)
        return result
    }

    public func rawValues(for keys: Set<String>) -> [String: Any] {
        lock.withLock {
            var output: [String: Any] = [:]
            for key in keys where values[key] != nil {
                output[key] = values[key]
            }
            return output
        }
    }

    // MARK: Subscriptions

    /// Subscribe to changes for `keys` (nil ⇒ any change). Callback runs on the main thread.
    public func subscribe(keys: Set<String>?, _ callback: @escaping @Sendable () -> Void) -> StoreSubscription {
        let id = UUID()
        lock.withLock { subscribers[id] = Subscriber(keys: keys, callback: callback) }
        return StoreSubscription { [weak self] in
            self?.lock.withLock { _ = self?.subscribers.removeValue(forKey: id) }
        }
    }

    // MARK: Internals

    private func captureBeforeValue(for key: String) {
        if transactionDepth > 0 {
            if !pendingChanges.contains(key), let old = values[key] {
                pendingBeforeValues[key] = old
            }
        } else if let old = values[key] {
            pendingBeforeValues[key] = old
        }
    }

    /// Commit hooks run under the store lock; notifications fire after unlock.
    private func didCommit(_ context: ActionContext?, _ changed: Set<String>) {
        var before: [String: Any] = [:]
        for key in changed {
            if let value = pendingBeforeValues[key] {
                before[key] = value
            }
        }
        pendingBeforeValues.removeAll()
        undo?.recordCommit(changed, before)
        logger?.log(context, changed, self)
    }

    /// Callbacks whose key set intersects `changed`. Must be called under `lock`.
    private func subscribers(for changed: Set<String>) -> [@Sendable () -> Void] {
        guard !changed.isEmpty else { return [] }
        return subscribers.values.compactMap { sub in
            guard let keys = sub.keys else { return sub.callback }
            return keys.isDisjoint(with: changed) ? nil : sub.callback
        }
    }

    private func deliver(_ callbacks: [@Sendable () -> Void]) {
        guard !callbacks.isEmpty else { return }
        let fire: @Sendable () -> Void = { for cb in callbacks { cb() } }
        if Thread.isMainThread { fire() } else { DispatchQueue.main.async(execute: fire) }
    }
}

/// Cancels a subscription on `cancel()` or deinit.
public final class StoreSubscription: @unchecked Sendable {
    private var onCancel: (() -> Void)?
    private let lock = NSLock()
    init(_ onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    public func cancel() {
        lock.withLock {
            onCancel?()
            onCancel = nil
        }
    }
    deinit { cancel() }
}

/// Conformance added to every `@Store` type, exposing its backing storage.
public protocol SwustandStore: Sendable {
    var _storage: StoreStorage { get }
}

/// Conformance added to `@Store(.singleton)` types, exposing the shared instance.
public protocol SingletonStore: SwustandStore {
    static var shared: Self { get }
}
