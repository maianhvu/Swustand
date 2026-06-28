// Compile-only coverage: every `@Select` form and `.providesStore` must type-check in a View.
#if canImport(SwiftUI)
import SwiftUI
@testable import Swustand

private let globalInstance = CounterStore()

private struct DemoView: View {
    // Type-based, singleton-resolved:
    @Select(SingletonCounter.self, \.n) private var n                       // keypath
    @Select(SingletonCounter.self, SingletonCounter.Selectors.n) private var n2   // selector
    @Select(SingletonCounter.self, SingletonCounter.Selectors.inc) private var inc // action () -> Void

    // Type-based, environment-resolved:
    @Select(CounterStore.self, \.count) private var providedCount

    // Explicit instance:
    @Select(globalInstance, \.count) private var instanceCount
    @Select(globalInstance, CounterStore.Selectors.add) private var instanceAdd  // (Int) -> Void

    var body: some View {
        VStack {
            Text("\(n) \(n2) \(providedCount) \(instanceCount)")
            Button("inc") { inc() }
            Button("add") { instanceAdd(3) }
        }
    }
}

private struct ParentView: View {
    let store = CounterStore()
    var body: some View {
        DemoView().providesStore(store)   // resolves @Select(CounterStore.self, …) in DemoView
    }
}
#endif
