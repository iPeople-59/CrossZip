import SwiftUI
@main struct CrossZipApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("CrossZip",id:"main") {
            ContentView(model:AppModel.shared).frame(minWidth:760,minHeight:680)
        }
        .defaultSize(width:850,height:780)
        .commands { CommandGroup(replacing:.newItem) { } }
    }
}
