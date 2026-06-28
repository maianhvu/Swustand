import Testing
import Foundation
@testable import Swustand

@Store(.instantiated)
struct CounterStore {
    var count: Int = 0
    var label: String = "init"

    func increment() { count += 1 }
    func decrement() { count -= 1 }
    func add(_ n: Int) { count += n }
    func addTwo(_ a: Int, _ b: Int) { count += a + b }
    func setLabel(_ s: String) { label = s }
    func bump() {
        count += 1
        label = "bumped"
    }

    // Partial-returning action: computes its mutation and returns it.
    func scale(_ factor: Int) -> Partial { Partial(count: count * factor) }

    var doubled: Int { count * 2 }
}

@Suite struct StoreBehavior {
    @Test func initialValuesFromDefaults() {
        let store = CounterStore()
        #expect(store.count == 0)
        #expect(store.label == "init")
    }

    @Test func voidActionMutates() {
        let store = CounterStore()
        store.increment()
        store.increment()
        store.decrement()
        #expect(store.count == 1)
    }

    @Test func argActionCarriesPayload() {
        let store = CounterStore()
        store.add(10)
        store.add(5)
        #expect(store.count == 15)
    }

    @Test func twoArgAction() {
        let store = CounterStore()
        store.addTwo(3, 4)
        #expect(store.count == 7)
    }

    @Test func stringAction() {
        let store = CounterStore()
        store.setLabel("hello")
        #expect(store.label == "hello")
    }

    @Test func compoundActionAppliesAllFields() {
        let store = CounterStore()
        store.bump()
        #expect(store.count == 1)
        #expect(store.label == "bumped")
    }

    @Test func computedDerives() {
        let store = CounterStore()
        store.add(21)
        #expect(store.doubled == 42)
    }

    @Test func instancesAreIndependent() {
        let a = CounterStore()
        let b = CounterStore()
        a.increment()
        #expect(a.count == 1)
        #expect(b.count == 0)   // separate storage per instance
    }

    @Test func concurrentIncrementsAreAtomic() {
        let store = CounterStore()
        DispatchQueue.concurrentPerform(iterations: 10_000) { _ in store.increment() }
        #expect(store.count == 10_000)
    }

    @Test func concurrentCompoundActionsStayConsistent() {
        let store = CounterStore()
        DispatchQueue.concurrentPerform(iterations: 2_000) { _ in store.bump() }
        #expect(store.count == 2_000)   // each bump's count+=1 atomic
    }
}
