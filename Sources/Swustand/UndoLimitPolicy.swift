/// Per-field undo retention for `@UndoLimit`.
public enum UndoLimitPolicy: Sendable {
    /// Exclude this field from undo history.
    case never
    /// No per-field cap — the key is kept in every timeline entry.
    case unbounded
}
