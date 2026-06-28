import Testing
import Foundation
@testable import Swustand

@Suite struct SelectRuntime {
    // MARK: storage notifications (the plumbing @Select observes)

    @Test func storageNotifiesSubscriberOfChangedKey() async {
        let store = CounterStore()
        let fired = Flag()
        let sub = store._storage.subscribe(keys: ["count"]) { fired.set() }
        store.increment()
        await pump()
        #expect(fired.value)
        sub.cancel()
    }

    @Test func storageIgnoresUnrelatedKeys() async {
        let store = CounterStore()
        let fired = Flag()
        let sub = store._storage.subscribe(keys: ["label"]) { fired.set() }
        store.increment()              // changes count, not label
        await pump()
        #expect(!fired.value)
        sub.cancel()
    }

    @Test func cancelledSubscriptionStopsFiring() async {
        let store = CounterStore()
        let count = Counter2()
        let sub = store._storage.subscribe(keys: nil) { count.bump() }
        store.increment()
        await pump()
        sub.cancel()
        store.increment()
        await pump()
        #expect(count.value == 1)
    }

    // MARK: SelectObserver

    @Test func observerRepublishesOnChange() async {
        let store = CounterStore()
        let observer = SelectObserver<Int>()
        observer.bind(to: store._storage, keys: ["count"])
        let willChange = Counter2()
        let token = observer.objectWillChange.sink { _ in willChange.bump() }
        store.increment()
        await pump()
        #expect(willChange.value >= 1)
        _ = token
    }

    // MARK: store resolution

    @Test func resolvesExplicitInstance() {
        let store = CounterStore()
        let resolved = _resolveSwustandStore(CounterStore.self, explicit: store, registry: .init())
        #expect(resolved?._storage === store._storage)
    }

    @Test func resolvesFromRegistry() {
        let store = CounterStore()
        var registry = SwustandStoreRegistry()
        registry.stores[ObjectIdentifier(CounterStore.self)] = store
        let resolved = _resolveSwustandStore(CounterStore.self, explicit: nil, registry: registry)
        #expect(resolved?._storage === store._storage)
    }

    @Test func resolvesSingletonShared() {
        let resolved = _resolveSwustandStore(SingletonCounter.self, explicit: nil, registry: .init())
        #expect(resolved?._storage === SingletonCounter.shared._storage)
    }

    @Test func unresolvableInstantiatedReturnsNil() {
        // No explicit, not in registry, not a singleton ⇒ nil (caller traps).
        let resolved = _resolveSwustandStore(CounterStore.self, explicit: nil, registry: .init())
        #expect(resolved == nil)
    }
}

// MARK: helpers

private func pump() async {
    try? await Task.sleep(nanoseconds: 60_000_000)
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock(); private var v = false
    var value: Bool { lock.withLock { v } }
    func set() { lock.withLock { v = true } }
    func reset() { lock.withLock { v = false } }
}

final class Counter2: @unchecked Sendable {
    private let lock = NSLock(); private var v = 0
    var value: Int { lock.withLock { v } }
    func bump() { lock.withLock { v += 1 } }
}
