import SwiftUI

struct RootView: View {
    var body: some View {
        if PlatformIDiom.isPhone {
            PhoneRootView()
        } else {
            PadRootView()
        }
    }
}
