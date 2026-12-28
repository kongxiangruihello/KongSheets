import SwiftUI

struct AppUpdateView: View {
    @ObservedObject var controller: AppUpdateController
    var returnToSheet: () -> Void = {}
    var install: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Image(systemName:"arrow.down.app").font(.largeTitle).foregroundStyle(Color(nsColor:green)); VStack(alignment: .leading) { Text("KongSheets 更新").font(.title2.bold()); Text("当前版本 "+controller.current.description).foregroundStyle(.secondary) }; Spacer(); SwiftUI.Button("返回表格", action: returnToSheet).keyboardShortcut(.cancelAction) }
            Text(controller.message).textSelection(.enabled).accessibilityLabel("更新状态").accessibilityValue(controller.message)
            if controller.phase == .downloading {
                ProgressView(value: controller.progress.fraction).accessibilityLabel("更新下载进度")
                Text(controller.progress.label).monospacedDigit().accessibilityLabel("已下载大小和百分比").accessibilityValue(controller.progress.label)
            } else if controller.busy { ProgressView().controlSize(.small) }
            if let release = controller.release {
                Text("最新正式版本 "+release.version.description).font(.headline)
                ScrollView { Text(release.notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(minHeight: 100, maxHeight: .infinity)
            } else { Spacer(minLength: 20) }
            Text("下载时可以继续编辑。安装前保存所有工作簿，更新后自动重新打开应用并保留上一版本。").font(.caption).foregroundStyle(.secondary)
            HStack {
                SwiftUI.Button("检查更新") { controller.check() }.disabled(controller.busy)
                if controller.canDownload { SwiftUI.Button("下载更新") { controller.download() }.keyboardShortcut(.defaultAction) }
                if controller.canInstall { SwiftUI.Button("安装并重新打开", action: install).keyboardShortcut(.defaultAction) }
                if controller.file != nil && !controller.busy { Menu("手动安装") { SwiftUI.Button("打开安装包") { controller.openInstaller() }; SwiftUI.Button("在访达中显示") { if let file = controller.file { NSWorkspace.shared.activateFileViewerSelecting([file]) } } } }
                if controller.busy && controller.phase != .installing { SwiftUI.Button("取消") { controller.cancel() } }
                Spacer()
                if let release = controller.release { Link("发布页面", destination: release.page) }
            }
            if let result = controller.installationResult {
                Text(result.message).font(.caption).foregroundStyle(.secondary)
                if let backup = result.backup, FileManager.default.fileExists(atPath: backup.path) { SwiftUI.Button("在访达中显示上一版本") { NSWorkspace.shared.activateFileViewerSelecting([backup]) }.font(.caption) }
            }
        }.padding(24).frame(minWidth: 500, minHeight: 480).tint(Color(nsColor:green))
    }
}

@MainActor final class AppUpdateWindow {
    static let shared = AppUpdateWindow()
    private var window: NSWindow?
    private lazy var controller: AppUpdateController = {
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.4.0"
        return AppUpdateController(current:AppUpdateVersion(version) ?? AppUpdateVersion("1.4.0")!)
    }()
    func show() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 560), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "检查 KongSheets 更新"; window.identifier = NSUserInterfaceItemIdentifier("kongsheets-update"); window.contentMinSize = NSSize(width: 500, height: 480); window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent=true
            window.contentView = NSHostingView(rootView: AppUpdateView(controller: controller, returnToSheet: { [weak window] in window?.close() }, install: { [weak self] in self?.install() })); window.center(); self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        controller.loadInstallationResult(result)
        if !controller.canInstall{controller.check()}
    }
    private var result:URL{Storage.root.appendingPathComponent("Updates/last-install.json")}
    private func install(){
        controller.install(target:Bundle.main.bundleURL,expectedIdentifier:"com.kongoffice.KongSheets",resultURL:result,parentLaunchDate:NSRunningApplication.current.launchDate){job,complete in
            guard app.closeAll(true) else{throw UpdateError(message:"已取消保存，未安装更新。")}
            Task { @MainActor in
                do{
                    try await AppUpdateInstaller.launchHelper(job)
                    guard app.closeAll(true) else{throw UpdateError(message:"工作簿未保存，已取消安装。")}
                    NSApp.terminate(nil)
                }catch{
                    try? job.signal(job.work.appendingPathComponent("abort"))
                    complete(error)
                }
            }
        }
    }
}
