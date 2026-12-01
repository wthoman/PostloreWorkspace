import SwiftUI
import AppKit

/// App icon: the co-pilot waving from its Orbit planet, drawn with the app's own renderers.
struct IconView: View {
    var body: some View {
        AvatarScene(avatar: .init(color: .purple, accessory: .headphones), outcome: .state(.orbit),
                    characterHeight: 0.74, groundLevel: 0.9, animated: false)
            .frame(width: 1024, height: 1024)
    }
}

@main struct Main {
    @MainActor static func main() {
        let r = ImageRenderer(content: IconView())
        r.scale = 1
        guard let cg = r.cgImage else { print("render failed"); return }
        try! NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "icon.png"))
        print("wrote icon.png")
    }
}
