# Swustand

A [Zustand](https://zustand.docs.pmnd.rs/)-style state container for Swift, built around a
`@Store` macro. Write a plain `struct`; Swustand makes it a thread-safe, observable,
SwiftUI-native store. Lock-protected and usable from any thread.

## Requirements

- Swift 6.3+ (strict concurrency, language mode v6)
- macOS 14+ / iOS 17+ / tvOS 17+ / watchOS 10+

## Installation

Swustand is a Swift package. Add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/maianhvu/Swustand.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: ["Swustand"]),
]
```

Or in Xcode: **File ▸ Add Package Dependencies…** and point it at the repository URL (or
**Add Local…** for a local checkout). Then `import Swustand`.

## Defining a store

```swift
import Swustand

@Store
struct CounterStore {
    var count: Int = 0          // state (explicit type required)
    var label: String = ""

    func increment() { count += 1 }        // action — body runs atomically
    func add(_ n: Int) { count += n }      // action with a payload
    var doubled: Int { count * 2 }         // derived (computed)

    // Partial-returning action: compute the mutation and return it (also applied).
    func scaled(by f: Int) -> Partial { Partial(count: count * f) }
}
```

What the macro does:

- **State** — each stored `var` becomes a reference-backed computed property over a
  shared, lock-guarded storage. That's what lets a *non-`mutating`* method like
  `increment()` write to `count`.
- **Actions** — methods returning `Void` (or `Partial`) have their whole body wrapped in
  a single store transaction, so `count += 1` and multi-field mutations are atomic and
  emit one coalesced change notification.
- **Derived** — read-only computed properties are recomputed (under the lock) on read.
- **Selectors** — a `Selectors` namespace is generated: `CounterStore.Selectors.count`,
  `.doubled`, `.increment`, … each a typed `StoreSelector` carrying its `Root` and `Value`.
- **Partial** — an optional mirror of state with a memberwise init; only set fields apply.

## Instance model

```swift
@Store                       // auto: all-defaulted + no custom init ⇒ singleton
@Store(.singleton)           // one shared instance, exposed as .shared
@Store(.instantiated)        // create your own instances
```

A `@Store` type must be constructible with **no arguments** — the macro emits a compile
error for an initializer that requires parameters, or for a state property with no default
and no parameterless `init()`.

## Using it in SwiftUI

```swift
struct CounterView: View {
    // Singleton- or environment-resolved, by key path or selector:
    @Select(CounterStore.self, \.count)                       private var count
    @Select(CounterStore.self, CounterStore.Selectors.doubled) private var doubled
    @Select(CounterStore.self, CounterStore.Selectors.increment) private var increment

    var body: some View {
        Button("\(count) (×2 = \(doubled))") { increment() }
    }
}
```

`@Select` re-renders the view when the selected state/derived slice changes; an action
selector just hands you the callable. When the selected value is `Equatable`, Swustand
skips redundant re-renders if the value did not actually change (Zustand's default
selector behavior).

Forms:

```swift
@Select(MyStore.self, \.count)                 // key path (state / derived)
@Select(MyStore.self, MyStore.Selectors.count) // selector (state / derived / action)
@Select(myInstance, \.count)                   // explicit instance
```

Provide an instance to a subtree (instead of the singleton):

```swift
ContentView().providesStore(myStore)
```

Outside SwiftUI, just hold the store and call it:

```swift
CounterStore.shared.increment()
let s = CounterStore(); s.add(5); print(s.count)
```

## Persistence

Add `@Persist` next to `@Store` (and declare `Codable`) to make a store survive launches.
State is rehydrated on construction and re-saved — coalesced — on every change.

```swift
import Swustand

@Persist
@Store(.singleton)
struct Settings: Codable {
    var theme: String = "light"
    var fontSize: Int = 14
    @Transient var scratch: Int = 0     // excluded; resets to its default on load
}
```

- **`@Transient`** drops a property from persistence; on rehydration it keeps its default.
- The store's `Codable` is generated for you (synthesis can't see the storage-backed
  properties), excluding `@Transient` fields. `Partial` becomes `Codable` too; when any field
  is `@Transient`, a separate `PersistedPartial` mirrors only the persisted subset.

Options:

```swift
@Persist(key: "settings",          // storage key (default: the type name)
         version: 2,               // schema version stamped into the blob
         using: myPersister,       // a StatePersister (default: UserDefaultsPersister)
         skipHydration: true)      // don't auto-load; call `await store.restore()` yourself
```

Lifecycle hooks the store may define:

```swift
// Called after a successful restore.
func onRehydrate() { … }

// On a version mismatch: transform the old payload, or return nil to discard.
static func migrate(_ data: Data, from version: Int) -> Data? { … }
```

Without a `migrate`, a version mismatch discards the saved data and keeps defaults.

### Persisters

`StatePersister` is an async protocol, so disk/network/Keychain I/O stays off the main thread:

```swift
public protocol StatePersister: Sendable {
    func load(forKey key: String) async -> Data?
    func save(_ data: Data, forKey key: String) async
    func remove(forKey key: String) async
}
```

Built in: `UserDefaultsPersister` (default) and `SwiftDataPersister` (a SwiftData-backed
`actor`). Implement the protocol for anything else.

Hydration is asynchronous: a fresh store shows its defaults until the load completes (which
updates `@Select` views reactively), or you can `await store.restore()` for a deterministic
point. Saves are atomic per action and coalesced — a multi-field action writes once.

## Undo / redo

Add `@Undoable` next to `@Store` for temporal history (Zustand's zundo middleware). Every
state field is tracked by default; one user action = one timeline entry = one `undo()`.

```swift
@Undoable
@Store(.instantiated)
struct Editor {
    var text: String = ""
    @UndoLimit(.never) var cursor: Int = 0   // excluded from history
    func type(_ s: String) { text += s }
}
```

- **`@Undoable(limit: N)`** on the struct caps the number of timeline entries store-wide.
- **`@UndoLimit(N)`** on a field caps how many recent entries retain that key.
- **`@UndoLimit(.never)`** excludes a field (often combined with `@Transient`).
- **`@UndoLimit(.unbounded)`** removes any per-field cap for that key.
- **`undo()` / `redo()` / `clearHistory()`** and **`canUndo` / `canRedo`** are generated.
- **`@UndoState(Editor.self)`** exposes reactive `.canUndo` / `.canRedo` in SwiftUI.

Field-level limits use `@UndoLimit` (peer-only) because Swift macros cannot attach
`member` roles to properties.

## Devtools logging

Add `@Log` next to `@Store` to log every committed change. Action names and definition sites
(`#fileID`, `#function`, `#line`) are captured automatically.

```swift
@Log(label: "Editor", using: myLogger)   // `using` defaults to os.Logger / print
@Store(.instantiated)
struct Editor {
    var count: Int = 0
    func increment() { count += 1 }
}
```

Implement `StoreLogger` for a custom sink; each log entry carries the store label, action
name, call site, changed keys, and stringified new values.

## Concurrency model

All state lives behind one recursive lock inside a reference-backed storage object, so
reads and actions are safe from any thread. Action bodies are atomic; re-entrant reads and
nested action calls are fine. Change notifications (and SwiftUI updates) are coalesced per
transaction and delivered on the main thread.

## Notes & limits

- State properties need an explicit type annotation (`var count: Int = 0`).
- `@Persist` requires `@Store` + a declared `Codable` conformance, and relies on the
  generated initializer (no custom `init`). Every non-`@Transient` state type must be `Codable`.
- `@Undoable` and `@Log` also rely on the generated initializer (no custom `init`).
- The selector is referenced as `MyStore.Selectors.x` rather than a bare `.x` — Swift
  macros can't synthesize the extension a leading-dot selector would require, and a bare
  `.x` can't resolve through a generic `@Select`.
- Built and tested on Swift 6.3 (strict concurrency), macOS 14+ / iOS 17+ (parameter packs
  / macro requirements).
