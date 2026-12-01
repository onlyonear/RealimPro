import SwiftUI
import UIKit

enum PlatformIDiom {
    static var isPhone: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }
}
