import StreetPiCore
import SwiftUI

struct ServiceMissingControl: View {
    var service: PiService

    var body: some View {
        PlainTile(
            title: "What this phone cannot change",
            line: service.missingControl,
            theme: .house
        )
    }
}
