import Testing
import Foundation
@testable import Swustand

#if canImport(Combine)
import Combine
#endif

@Store(.instantiated)
struct EqualityCounter {
    var count: Int = 0
    func setCount(_ value: Int) { count = value }
    func noop() { count = count }
}

@Store(.instantiated)
struct NonEquatableHolder {
    final class Token: @unchecked Sendable {}
    var token: Token = Token()
    func refresh() { token = Token() }
}

@Suite struct SelectEquality {
    @Test func equatableNoRepublishOnSameValue() async {
        let store = EqualityCounter()
        let observer = SelectObserver<Int>()
        observer.bind(to: store._storage, keys: ["count"]) { store.count }
        let counter = Counter2()
        let token = observer.objectWillChange.sink { _ in counter.bump() }
        store.noop()
        await pump()
        #expect(counter.value == 0)
        _ = token
    }

    @Test func republishOnChange() async {
        let store = EqualityCounter()
        let observer = SelectObserver<Int>()
        observer.bind(to: store._storage, keys: ["count"]) { store.count }
        let counter = Counter2()
        let token = observer.objectWillChange.sink { _ in counter.bump() }
        store.setCount(5)
        await pump()
        #expect(counter.value >= 1)
        _ = token
    }

    @Test func nonEquatableFallsBackToAlwaysNotify() async {
        let store = NonEquatableHolder()
        let observer = SelectObserver<NonEquatableHolder.Token>()
        observer.bind(to: store._storage, keys: ["token"]) { store.token }
        let counter = Counter2()
        let token = observer.objectWillChange.sink { _ in counter.bump() }
        store.refresh()
        await pump()
        #expect(counter.value >= 1)
        _ = token
    }

    @Test func valuesEqualUnitCases() {
        #expect(_swustandValuesEqual(1, 1))
        #expect(!_swustandValuesEqual(1, 2))
        #expect(_swustandValuesEqual([1, 2], [1, 2]))
        #expect(_swustandValuesEqual(Optional(1), Optional(1)))
        #expect(!_swustandValuesEqual(Optional(1), Optional(2)))
        struct NotEquatable {}
        #expect(!_swustandValuesEqual(NotEquatable(), NotEquatable()))
    }

    @Test func seedOnceStillFiresAfterRebindViaUpdate() async {
        let store = EqualityCounter()
        let observer = SelectObserver<Int>()
        observer.bind(to: store._storage, keys: ["count"]) { store.count }
        observer.bind(to: store._storage, keys: ["count"]) { store.count }
        let counter = Counter2()
        let token = observer.objectWillChange.sink { _ in counter.bump() }
        store.setCount(1)
        await pump()
        #expect(counter.value >= 1)
        _ = token
    }
}

private func pump() async {
    try? await Task.sleep(nanoseconds: 60_000_000)
}
