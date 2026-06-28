#if canImport(Combine)
import Combine
#endif

#if canImport(SwiftUI)
import SwiftUI

private final class _SwustandUndoReadBox: @unchecked Sendable {
    let read: () -> SwustandUndoState
    init(_ read: @escaping () -> SwustandUndoState) { self.read = read }
}

public struct SwustandUndoState: Equatable {
    public var canUndo: Bool
    public var canRedo: Bool

    public init(canUndo: Bool, canRedo: Bool) {
        self.canUndo = canUndo
        self.canRedo = canRedo
    }
}

/// Observes undo/redo availability on a store and republishes when it may have changed.
public final class UndoStateObserver: ObservableObject, @unchecked Sendable {
    public let objectWillChange = ObservableObjectPublisher()
    private var subscription: StoreSubscription?
    private var boundID: ObjectIdentifier?
    private var lastValue = SwustandUndoState(canUndo: false, canRedo: false)

    public init() {}

    public func bind(to storage: StoreStorage, read: @escaping () -> SwustandUndoState) {
        let id = ObjectIdentifier(storage)
        guard boundID != id else { return }
        boundID = id
        lastValue = read()
        let readBox = _SwustandUndoReadBox(read)
        subscription = storage.subscribe(keys: nil) { [weak self] in
            guard let self else { return }
            let new = readBox.read()
            if self.lastValue == new { return }
            self.lastValue = new
            self.objectWillChange.send()
        }
    }
}

/// Exposes `.canUndo` / `.canRedo` for a store with `@Undoable`, updating after every commit.
@propertyWrapper
public struct UndoState<Root: SwustandStore>: DynamicProperty {
    @Environment(\.swustandStores) private var registry
    @StateObject private var observer = UndoStateObserver()

    private let explicitStore: Root?

    public init(_ type: Root.Type) {
        self.explicitStore = nil
    }

    public init(_ store: Root) {
        self.explicitStore = store
    }

    private func resolved() -> Root {
        guard let store = _resolveSwustandStore(Root.self, explicit: explicitStore, registry: registry) else {
            fatalError("Swustand: no store available for \(Root.self). Pass an instance, use .providesStore(_:), or declare @Store(.singleton).")
        }
        return store
    }

    private func currentState(for store: Root) -> SwustandUndoState {
        let box = store._storage.undo
        return SwustandUndoState(canUndo: box?.canUndo ?? false, canRedo: box?.canRedo ?? false)
    }

    public func update() {
        let store = resolved()
        observer.bind(to: store._storage) { [store] in
            let box = store._storage.undo
            return SwustandUndoState(canUndo: box?.canUndo ?? false, canRedo: box?.canRedo ?? false)
        }
    }

    public var wrappedValue: SwustandUndoState {
        currentState(for: resolved())
    }
}
#endif
