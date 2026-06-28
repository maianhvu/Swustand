/// The set of stores injected into a SwiftUI environment via `.providesStore(_:)`,
/// keyed by store type.
public struct SwustandStoreRegistry: Sendable {
    public var stores: [ObjectIdentifier: any SwustandStore] = [:]
    public init() {}
}

/// Resolves which store instance a `@Select` should read, in priority order:
/// 1. an explicitly-passed instance, 2. an environment-provided one, 3. the singleton's
/// `.shared`. Returns `nil` when an instantiated store has no instance available.
public func _resolveSwustandStore<Root: SwustandStore>(
    _ type: Root.Type,
    explicit: Root?,
    registry: SwustandStoreRegistry
) -> Root? {
    if let explicit { return explicit }
    if let provided = registry.stores[ObjectIdentifier(Root.self)] as? Root { return provided }
    if let singleton = Root.self as? any SingletonStore.Type {
        return singleton.shared as? Root
    }
    return nil
}
