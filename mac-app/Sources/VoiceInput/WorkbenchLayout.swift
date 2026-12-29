import SwiftUI

enum WorkbenchLayout {
    static let mainWidth: CGFloat = 810
    static let mainHeight: CGFloat = 630
    static let sidebarWidth: CGFloat = 162
    static let settingsWidth: CGFloat = 740
    static let settingsHeight: CGFloat = 560
    static let settingsSidebarWidth: CGFloat = 144
    static let horizontalPadding: CGFloat = 20
    static let verticalPadding: CGFloat = 15
    static let spacing: CGFloat = 12
}

struct WorkbenchCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }
}
