#if canImport(Combine)
import Combine

private final class _SwustandReadBox<Value>: @unchecked Sendable {
    let read: () -> Value
    init(_ read: @escaping () -> Value) { self.read = read }
}

/// Observes one store's storage and republishes to SwiftUI when the selected keys change.
/// Re-binds (and re-subscribes) only when the underlying storage identity changes, so an
/// environment-provided store can be swapped without leaking subscriptions.
public final class SelectObserver<Value>: ObservableObject, @unchecked Sendable {
    public let objectWillChange = ObservableObjectPublisher()
    private var subscription: StoreSubscription?
    private var boundID: ObjectIdentifier?
    private var lastValue: Value?

    public init() {}

    /// Legacy binding without value-equality gating (always notifies on matching key changes).
    public func bind(to storage: StoreStorage, keys: Set<String>?) {
        let id = ObjectIdentifier(storage)
        guard boundID != id else { return }
        boundID = id
        lastValue = nil
        subscription = storage.subscribe(keys: keys) { [weak self] in
            self?.objectWillChange.send()
        }
    }

    /// Binds with value-equality gating when `Value: Equatable`.
    public func bind(to storage: StoreStorage, keys: Set<String>?, read: @escaping () -> Value) {
        let id = ObjectIdentifier(storage)
        guard boundID != id else { return }
        boundID = id
        lastValue = read()
        let readBox = _SwustandReadBox(read)
        subscription = storage.subscribe(keys: keys) { [weak self] in
            guard let self else { return }
            let new = readBox.read()
            if let last = self.lastValue, _swustandValuesEqual(last, new) { return }
            self.lastValue = new
            self.objectWillChange.send()
        }
    }
}
#endif

#if canImport(SwiftUI)
import SwiftUI

private struct SwustandStoresKey: EnvironmentKey {
    static let defaultValue = SwustandStoreRegistry()
}

extension EnvironmentValues {
    var swustandStores: SwustandStoreRegistry {
        get { self[SwustandStoresKey.self] }
        set { self[SwustandStoresKey.self] = newValue }
    }
}

extension View {
    /// Provides a store instance to this view's subtree. Descendant `@Select(StoreType.self, …)`
    /// resolve to this instance instead of the singleton.
    public func providesStore<S: SwustandStore>(_ store: S) -> some View {
        transformEnvironment(\.swustandStores) { $0.stores[ObjectIdentifier(S.self)] = store }
    }
}

/// Selects a slice of a store into a SwiftUI view, re-rendering when it changes.
///
/// ```
/// @Select(MyStore.self, \.count)             var count       // singleton or environment
/// @Select(MyStore.self, MyStore.Selectors.increment) var increment
/// @Select(myStoreInstance, \.count)          var count       // explicit instance
/// ```
@propertyWrapper
public struct Select<Root: SwustandStore, Value>: DynamicProperty {
    @Environment(\.swustandStores) private var registry
    @StateObject private var observer = SelectObserver<Value>()

    private let explicitStore: Root?
    private let read: (Root) -> Value
    private let keys: Set<String>?

    public init(_ store: Root, _ keyPath: KeyPath<Root, Value>) {
        self.explicitStore = store
        self.read = { $0[keyPath: keyPath] }
        self.keys = nil
    }

    public init(_ store: Root, _ selector: StoreSelector<Root, Value>) {
        self.explicitStore = store
        self.read = selector.get
        self.keys = selector.keys
    }

    public init(_ type: Root.Type, _ keyPath: KeyPath<Root, Value>) {
        self.explicitStore = nil
        self.read = { $0[keyPath: keyPath] }
        self.keys = nil
    }

    public init(_ type: Root.Type, _ selector: StoreSelector<Root, Value>) {
        self.explicitStore = nil
        self.read = selector.get
        self.keys = selector.keys
    }

    private func resolved() -> Root {
        guard let store = _resolveSwustandStore(Root.self, explicit: explicitStore, registry: registry) else {
            fatalError("Swustand: no store available for \(Root.self). Pass an instance, use .providesStore(_:), or declare @Store(.singleton).")
        }
        return store
    }

    public func update() {
        let store = resolved()
        observer.bind(to: store._storage, keys: keys) { [read, store] in read(store) }
    }

    public var wrappedValue: Value { read(resolved()) }
}
#endif
