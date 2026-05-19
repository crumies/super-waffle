
import SwiftUI
import UIKit

struct BundledImage: View {
    let name: String

    var body: some View {
        if let path = Bundle.main.path(forResource: name, ofType: "png"),
           let uiImage = UIImage(contentsOfFile: path) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "photo")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.cyan)
        }
    }
}

struct AptumMark: View {
    var body: some View {
        BundledImage(name: "AppLogo")
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
