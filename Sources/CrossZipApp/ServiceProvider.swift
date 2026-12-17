import AppKit
import CrossZipCore

@MainActor final class ServiceProvider: NSObject {
    @objc func createZIP(_ pasteboard: NSPasteboard,userData: String?,error: AutoreleasingUnsafeMutablePointer<NSString?>) { receive(pasteboard,.createZIP,error) }
    @objc func convertZIP(_ pasteboard: NSPasteboard,userData: String?,error: AutoreleasingUnsafeMutablePointer<NSString?>) { receive(pasteboard,.convertZIP,error) }
    @objc func extractRAR(_ pasteboard: NSPasteboard,userData: String?,error: AutoreleasingUnsafeMutablePointer<NSString?>) { receive(pasteboard,.extractRAR,error) }
    private func receive(_ pasteboard: NSPasteboard,_ operation: ArchiveOperation,_ error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        var urls=(pasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL]) ?? []
        if urls.isEmpty, let names=pasteboard.propertyList(forType:NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] { urls=names.map {URL(fileURLWithPath:$0)} }
        let model = AppModel.shared
        guard !urls.isEmpty else {
            error.pointee = model.tr("未选择文件。", "No files selected.") as NSString
            return
        }
        model.receive(urls, operation: operation, startImmediately: true)
        NSApp.activate(ignoringOtherApps:true)
        NSApp.windows.first(where:{$0.canBecomeMain})?.makeKeyAndOrderFront(nil)
    }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let provider=ServiceProvider()
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular); NSApp.servicesProvider=provider;NSUpdateDynamicServices()
    }
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps:true) }
    func application(_ application: NSApplication,open urls: [URL]) {
        let op: ArchiveOperation = urls.first?.pathExtension.lowercased()=="zip" ? .convertZIP:.extractRAR
        AppModel.shared.receive(urls,operation:op)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows flag: Bool)->Bool {
        if !flag { NSApp.windows.first(where:{$0.canBecomeMain})?.makeKeyAndOrderFront(nil) }; return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication)->Bool { !AppModel.shared.busy }
    func applicationShouldTerminate(_ sender: NSApplication)->NSApplication.TerminateReply {
        if AppModel.shared.busy { AppModel.shared.message=AppModel.shared.tr("请先取消或等待当前任务完成，再退出。","Cancel or finish the current task before quitting.");return .terminateCancel }
        return .terminateNow
    }
}
