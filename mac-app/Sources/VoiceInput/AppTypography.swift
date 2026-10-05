import SwiftUI

/// Shared typography for the main app window, independent of the selected page.
/// The recording overlay owns its typography separately.
enum AppTypography {
    static let primary = Font.system(size: 14)
    static let secondary = Font.system(size: 13)
    static let sectionTitle = Font.system(size: 16, weight: .semibold)
    static let pageTitle = Font.system(size: 24, weight: .semibold)
}
