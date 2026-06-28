import Testing
@testable import Swustand

// Fully public store: generated Selectors/Partial/shared must be public too.
@Store
public struct PublicStore {
    public var value: Int = 1
    public func bump() { value += 1 }
    public var tripled: Int { value * 3 }
}

// Public store with internal state — selectors are public, referencing internal `hidden`
// inside their initializer closures (must still compile).
@Store(.instantiated)
public struct PublicMixedStore {
    var hidden: Int = 0
    public func inc() { hidden += 1 }
}

@Suite struct Visibility {
    @Test func publicStoreSelectorsAndPartialUsable() {
        #expect(PublicStore.shared.tripled == 3)
        let sel: StoreSelector<PublicStore, Int> = PublicStore.Selectors.value
        #expect(sel.keys == ["value"])
        let partial = PublicStore.Partial(value: 9)
        #expect(partial.value == 9)
    }

    @Test func publicStoreWithInternalStateWorks() {
        let store = PublicMixedStore()
        store.inc()
        #expect(store.hidden == 1)
        #expect(PublicMixedStore.Selectors.hidden.get(store) == 1)
    }
}
