import Foundation

/// CSS pixel rectangle sent by the dashboard for a native player overlay.
struct PaneRect: Decodable, Equatable, Sendable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}
