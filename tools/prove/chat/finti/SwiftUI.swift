// Quel poco di Combine/SwiftUI che serve per far girare davvero ChatStore su Linux.
@_exported import Foundation
public protocol ObservableObject: AnyObject {}
public final class AnyCancellable: Hashable {
    let via: () -> Void
    init(_ v: @escaping () -> Void) { via = v }
    public func cancel() { via() }
    deinit { via() }
    public static func == (a: AnyCancellable, b: AnyCancellable) -> Bool { a === b }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(self)) }
}
public final class Annunci<T> {
    var ora: T
    var chi: [UUID: (T) -> Void] = [:]
    init(_ v: T) { ora = v }
    public func sink(_ f: @escaping (T) -> Void) -> AnyCancellable {
        let id = UUID(); chi[id] = f; f(ora)
        return AnyCancellable { [weak self] in self?.chi[id] = nil }
    }
}
@propertyWrapper public struct Published<T> {
    let a: Annunci<T>
    var v: T
    public init(wrappedValue: T) { a = Annunci(wrappedValue); v = wrappedValue }
    // come quello vero: avvisa PRIMA di cambiare
    public var wrappedValue: T { get { v } set { a.ora = newValue; a.chi.values.forEach { $0(newValue) }; v = newValue } }
    public var projectedValue: Annunci<T> { a }
}
