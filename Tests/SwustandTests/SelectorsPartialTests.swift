import Testing
@testable import Swustand

@Suite struct SelectorsAndPartial {
    // MARK: Selectors namespace

    @Test func stateSelectorReadsValueAndObservesItsKey() {
        let store = CounterStore()
        store.add(7)
        let sel = CounterStore.Selectors.count
        #expect(sel.get(store) == 7)
        #expect(sel.keys == ["count"])
    }

    @Test func computedSelectorObservesAllChanges() {
        let store = CounterStore()
        store.add(5)
        let sel = CounterStore.Selectors.doubled
        #expect(sel.get(store) == 10)
        #expect(sel.keys == nil)   // derived ⇒ recompute on any change
    }

    @Test func actionSelectorYieldsCallableAndObservesNothing() {
        let store = CounterStore()
        let inc = CounterStore.Selectors.increment
        #expect(inc.keys == [])
        inc.get(store)()
        inc.get(store)()
        #expect(store.count == 2)
    }

    @Test func argActionSelectorIsTypedCallable() {
        let store = CounterStore()
        let add: (Int) -> Void = CounterStore.Selectors.add.get(store)
        add(9)
        #expect(store.count == 9)
    }

    // MARK: Partial

    @Test func partialAppliesOnlySetFields() {
        let store = CounterStore()
        store.setLabel("keep")
        let partial = CounterStore.Partial(count: 42)
        partial._apply(to: store)
        #expect(store.count == 42)
        #expect(store.label == "keep")   // label was nil in the partial ⇒ untouched
    }

    @Test func partialReturningActionAppliesAndReturns() {
        let store = CounterStore()
        store.add(3)
        let returned = store.scale(10)
        #expect(store.count == 30)        // applied
        #expect(returned.count == 30)     // and returned
    }
}
