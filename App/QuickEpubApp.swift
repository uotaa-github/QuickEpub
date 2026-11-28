import SwiftUI

@main
struct QuickEpubApp: App {
    var body: some Scene {
        Window("QuickEpub", id: "instructions") {
            Text("FinderでEPUBファイルを選択し、スペースキーを押してください。")
                .padding(28)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 360)
        }
        .windowResizability(.contentSize)
    }
}
