import Foundation

enum AccountLoadState: Equatable, Sendable {
    case unloaded
    case loading
    case loaded
    case failed(message: String)
}
