// Quel poco di Combine/SwiftUI che serve per far girare la chat vera su Linux.
@_exported import Foundation
public protocol ObservableObject: AnyObject {}
@propertyWrapper public struct Published<T> { public var wrappedValue: T; public init(wrappedValue: T) { self.wrappedValue = wrappedValue } }
