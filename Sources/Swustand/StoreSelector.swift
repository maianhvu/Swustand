/// A typed handle to one slice of a store: a state value, a derived value, or an action.
///
/// Generated into each store's `Selectors` namespace, e.g.
/// `StoreSelector<MyStore, Int>(name: "count", keys: ["count"]) { $0.count }`.
/// Carries `Root` and `Value` so `@Select` can infer both from a single argument.
public struct StoreSelector<Root, Value>: Sendable {
    /// Property name (for diagnostics / identity). Empty for closure selectors.
    public let name: String
    /// State keys to observe: `[name]` for state, `nil` for derived (observe all),
    /// `[]` for actions (no observation).
    public let keys: Set<String>?
    /// Reads the value (or returns the bound action callable) from a store instance.
    public let get: @Sendable (Root) -> Value

    public init(name: String, keys: Set<String>?, get: @escaping @Sendable (Root) -> Value) {
        self.name = name
        self.keys = keys
        self.get = get
    }
}
