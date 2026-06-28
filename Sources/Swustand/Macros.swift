/// How a `@Store` type is constructed.
public enum StoreMode: Sendable {
    /// Detect from the struct's shape: all-defaulted with no custom init ⇒ singleton,
    /// otherwise instantiated. A type that cannot be built with zero arguments is an error.
    case auto
    /// One shared instance per type, exposed as `.shared`.
    case singleton
    /// Caller-created instances; supply via `@Select(instance, …)` or `.providesStore(_:)`.
    case instantiated
}

/// Turns a plain `struct` into a thread-safe, observable Swustand store.
///
/// - Stored properties (must have an explicit type, e.g. `var count: Int = 0`) become state.
/// - Methods that mutate state are actions; their bodies run atomically under the store lock.
/// - A method returning `Partial` applies the returned partial.
/// - Read-only computed properties become derived selectors.
@attached(member, names: named(_storage), named(init), named(shared), named(Selectors), named(Partial), named(PersistedPartial))
@attached(memberAttribute)
@attached(extension, conformances: SwustandStore, SingletonStore)
public macro Store(_ mode: StoreMode = .auto) =
    #externalMacro(module: "SwustandMacros", type: "StoreMacro")

/// Adds persistence to a `@Store`. The struct must also be annotated `@Store` and declare
/// `Codable` conformance. State is rehydrated on construction and re-saved (coalesced) on
/// every change; `@Transient` properties are excluded and reset to their defaults on load.
///
/// - `key`: storage key (defaults to the type name).
/// - `version`: schema version stamped into the blob; on a mismatch the data is dropped
///   unless the store defines `static func migrate(_:from:) -> Data?`.
/// - `using`: a `StatePersister` backend (defaults to `UserDefaultsPersister`).
/// - `skipHydration`: when `true`, construction does not auto-load; call `await store.restore()`.
///
/// Optional lifecycle hooks the store may define: `func onRehydrate()` (after a restore),
/// `static func migrate(_ data: Data, from version: Int) -> Data?` (version mismatch).
@attached(member, names: named(CodingKeys), named(init), named(encode), named(restore), named(_swustandStartPersistence))
public macro Persist(
    key: String? = nil,
    version: Int = 0,
    using: (any StatePersister)? = nil,
    skipHydration: Bool = false
) = #externalMacro(module: "SwustandMacros", type: "PersistMacro")

/// Excludes a state property from persistence. On rehydration it keeps its default value
/// instead of being restored. Only meaningful on a `@Persist` store.
@attached(peer)
public macro Transient() = #externalMacro(module: "SwustandMacros", type: "TransientMacro")

/// Internal: rewrites a state property into reference-backed computed accessors.
@attached(accessor, names: named(init), named(get), named(set))
public macro _SwustandState() =
    #externalMacro(module: "SwustandMacros", type: "StateMacro")

/// Internal: wraps an action body in an atomic store transaction.
@attached(body)
public macro _SwustandAction(log: Bool = false) =
    #externalMacro(module: "SwustandMacros", type: "ActionMacro")

/// Field-level undo retention. `@UndoLimit(.never)` excludes a field; `@UndoLimit(.unbounded)`
/// removes any per-field cap; `@UndoLimit(N)` caps the key to its N most recent entries.
@attached(peer)
public macro UndoLimit(_ count: Int) =
    #externalMacro(module: "SwustandMacros", type: "UndoLimitMacro")

@attached(peer)
public macro UndoLimit(_ policy: UndoLimitPolicy) =
    #externalMacro(module: "SwustandMacros", type: "UndoLimitMacro")

/// Adds undo/redo history to a `@Store`. All state is tracked by default; `@Undoable(limit: N)`
/// on the struct caps the timeline. Use `@UndoLimit` on individual fields to override.
@attached(member, names: named(undo), named(redo), named(clearHistory),
          named(canUndo), named(canRedo), named(_swustandStartUndo))
public macro Undoable(limit: Int? = nil) =
    #externalMacro(module: "SwustandMacros", type: "UndoableMacro")

/// Logs every committed state change. Action names and definition sites are captured when
/// combined with `@Store` on a `@Log` store.
@attached(member, names: named(_swustandStartLog))
public macro Log(label: String? = nil, using: (any StoreLogger)? = nil) =
    #externalMacro(module: "SwustandMacros", type: "LogMacro")
