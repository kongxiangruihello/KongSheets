
// Compiled into a separate test host only. No fixture transport in distributed builds.
import Core
import KongSheetsUpdateKit

private struct FixtureTransport:AppUpdateTransport {
    let file:URL
    func latest() async throws -> AppUpdateRelease {
        let size=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize!
        return AppUpdateRelease(version:AppUpdateVersion(CommandLine.arguments[2])!,notes:"本地升级测试",page:file,asset:file,filename:"test.dmg",size:Int64(size),sha256:try UpdateInstallCore.digest(file))
    }
    func download(_ release:AppUpdateRelease,to destination:URL,progress:@escaping @Sendable (AppUpdateProgress)->Void) async throws {
        try FileManager.default.copyItem(at:file,to:destination)
    }
}

extension AppUpdateWindow {
    func testInstallClick() async throws {
        let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let source=folder.appendingPathComponent("test.dmg")
        let saved=folder.appendingPathComponent("saved.xlsx")
        app.start(Book(),"自动更新测试")
        guard let editor=app.editor else {fatalError("missing editor")}
        editor.destination=saved
        editor.formula.stringValue="升级前的内容"
        editor.commit()
        precondition(editor.dirty)
        controller=AppUpdateController(current:AppUpdateVersion("1.4.1")!,transport:FixtureTransport(file:source))
        show()
        for _ in 0..<100 where !controller.canDownload { try await Task.sleep(nanoseconds:100_000_000) }
        guard controller.canDownload else { fatalError(controller.message) }
        controller.download()
        for _ in 0..<150 where !controller.canInstall { try await Task.sleep(nanoseconds:100_000_000) }
        guard controller.canInstall else { fatalError(controller.message) }
        try await Task.sleep(nanoseconds:500_000_000)
        func find(_ view:NSView)->NSButton? {
            if let button=view as? NSButton, button.identifier?.rawValue=="KongSheets.Install" {return button}
            for child in view.subviews { if let button=find(child){return button} }
            return nil
        }
        guard let root=window?.contentView,let button=find(root),button.isEnabled,!button.isHiddenOrHasHiddenAncestor else{fatalError("missing install button")}
        let point=button.convert(NSPoint(x:button.bounds.midX,y:button.bounds.midY),to:root.superview)
        guard root.hitTest(point) === button else {fatalError("button covered")}
        button.performClick(nil)
        precondition(controller.phase == .preparingInstall)
        print("Verified visible install button, hit test and immediate response")
        for _ in 0..<1200 {
            if controller.phase == .failed {fatalError(controller.message)}
            try await Task.sleep(nanoseconds:100_000_000)
        }
        fatalError("Update did not terminate original app")
    }
}
