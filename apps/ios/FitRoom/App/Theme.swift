import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let value = UIColor(hex: hex)
        self.init(uiColor: value)
    }
}

extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}

enum FitRoomTheme {
    static let background = Color(hex: "#F2EFE8")
    static let surface = Color(hex: "#FCFAF6")
    static let ink = Color(hex: "#252722")
    static let secondary = Color(hex: "#73766D")
    static let accent = Color(hex: "#596B55")
    static let accentSoft = Color(hex: "#E2E8DD")
    static let warning = Color(hex: "#A25D45")
}
