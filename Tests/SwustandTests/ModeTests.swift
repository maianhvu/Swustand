import Testing
@testable import Swustand

@Store(.singleton)
struct SingletonCounter {
    var n: Int = 0
    func inc() { n += 1 }
}

// Auto-detected: all defaulted + no custom init ⇒ singleton.
@Store
struct AutoSingleton {
    var x: Int = 5
}

// Custom parameterless init ⇒ instantiated (auto), but still zero-arg constructible.
@Store(.instantiated)
struct CustomInitStore {
    var ready: Bool
    init() { ready = true }
    func flip() { ready.toggle() }
}

@Suite struct Modes {
    @Test func singletonExposesSharedWithStableStorage() {
        let a = SingletonCounter.shared
        a.inc()
        // Both reads of `.shared` refer to the same backing storage.
        #expect(SingletonCounter.shared.n == a.n)
    }

    @Test func autoAllDefaultedBecomesSingleton() {
        #expect(AutoSingleton.shared.x == 5)
    }

    @Test func customParameterlessInitRuns() {
        let store = CustomInitStore()
        #expect(store.ready == true)
        store.flip()
        #expect(store.ready == false)
    }
}
