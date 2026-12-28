import AppKit
import CryptoKit

private final class DownloadMeter:NSObject,URLSessionDownloadDelegate,@unchecked Sendable {
    let report:(Int64,Int64)->Void
    init(_ report:@escaping(Int64,Int64)->Void){self.report=report}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL){}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64){
        report(totalBytesWritten,totalBytesExpectedToWrite)
    }
}
private final class ProgressWindow {
    let window=NSPanel(contentRect:NSRect(x:0,y:0,width:448,height:158),styleMask:[.titled],backing:.buffered,defer:false)
    let heading=label("正在检查更新",16),detail=label("正在连接 GitHub…",12),bar=NSProgressIndicator()
    let cancel=Button("取消"){}
    init(){
        window.title="KongSheets  ·  软件更新";window.isReleasedWhenClosed=false;window.center()
        bar.minValue=0;bar.maxValue=100;bar.isIndeterminate=true;bar.startAnimation(nil)
        detail.textColor = .secondaryLabelColor
        bar.widthAnchor.constraint(equalToConstant:410).isActive=true
        let body=stack([heading,bar,detail,cancel],true)
        display(body,in:window)
    }
    func show(){window.makeKeyAndOrderFront(nil)}
    func stage(_ name:String,_ info:String){
        heading.stringValue=name;detail.stringValue=info
        bar.isIndeterminate=true;bar.startAnimation(nil)
    }
    func progress(_ bytes:Int64,_ size:Int64){
        let fmt={ (n:Int64) in ByteCountFormatter.string(fromByteCount:n,countStyle:.file) }
        if size>0{
            bar.isIndeterminate=false
            bar.doubleValue=min(100,Double(bytes)*100/Double(size))
            detail.stringValue="\(Int(bar.doubleValue))%     \(fmt(bytes)) / \(fmt(size))"
        }else{detail.stringValue="已下载 "+fmt(bytes)}
    }
}
enum Updater {
    struct Release:Decodable{
        let tag_name:String,assets:[Asset]
        struct Asset:Decodable{let name:String,digest:String?,browser_download_url:URL,size:Int64}
        func installer(_ v:String)throws->Asset{
            guard v.range(of:"^[0-9]+[.][0-9]+[.][0-9]+$",options:.regularExpression) != nil,tag_name=="v"+v else{throw Issue.invalid}
            let name="KongSheets-"+v+".pkg"
            guard let a=assets.first(where:{$0.name==name}),a.digest != nil,a.size>0,
                  a.browser_download_url.absoluteString=="https://github.com/kongxiangruihello/KongSheets/releases/download/v\(v)/\(name)" else{throw Issue.invalid}
            return a
        }
    }
    enum Issue:LocalizedError{
        case invalid,integrity,open
        var errorDescription:String?{
            switch self{
            case .invalid:return "未找到可验证的安装包。"
            case .integrity:return "文件大小或 SHA-256 校验失败，已停止安装。"
            case .open:return "无法打开系统安装器。"
            }
        }
    }
    static func testProgress()throws{
        let panel=ProgressWindow()
        panel.progress(256,1024)
        guard !panel.bar.isIndeterminate,panel.bar.doubleValue==25,panel.detail.stringValue.contains("25%") else{throw Issue.invalid}
        panel.stage("正在校验安装包","SHA-256")
        guard panel.bar.isIndeterminate else{throw Issue.invalid}
        let name="KongSheets-1.0.0.pkg"
        let url=URL(string:"https://github.com/kongxiangruihello/KongSheets/releases/download/v1.0.0/"+name)!
        let pkg=Release.Asset(name:name,digest:"sha256:test",browser_download_url:url,size:1024)
        let release=Release(tag_name:"v1.0.0",assets:[pkg])
        _=try release.installer("1.0.0")
        guard (try? release.installer("1.1.0"))==nil else{throw Issue.invalid}
    }
    private static var currentWindow:ProgressWindow?
    private static var job:Task<Void,Never>?
    static func check(_ manual:Bool,rollback:Bool=false){
        if let panel=currentWindow{if manual{panel.show()};return}
        let panel=ProgressWindow()
        currentWindow=panel
        panel.cancel.actionBlock={job?.cancel()}
        if manual{panel.show()}
        job=Task{ @MainActor in
            defer{panel.window.orderOut(nil);currentWindow=nil;job=nil}
            var confirmed=false
            do{
                let suffix=rollback ? "tags/v0.9.0":"latest"
                let endpoint=URL(string:"https://api.github.com/repos/kongxiangruihello/KongSheets/releases/"+suffix)!
                let (data,response)=try await URLSession.shared.data(from:endpoint)
                try Task.checkCancellation()
                guard (response as? HTTPURLResponse)?.statusCode==200 else{throw Issue.invalid}
                let release=try JSONDecoder().decode(Release.self,from:data)
                let current=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                let v=String(release.tag_name.dropFirst())
                let visible=panel.window.isVisible
                panel.window.orderOut(nil)
                guard rollback ? (v=="0.9.0" && current=="1.0.0"):(v.compare(current,options:.numeric) == .orderedDescending) else{if visible{_=alert("已是最新版本",current)};return}
                let asset=try release.installer(v)
                let title=rollback ? "回退至 KongSheets 0.9.0？":"发现 KongSheets "+v
                let detail=rollback ? "旧版不支持 1.0 新增函数、多标签及历史恢复。请先备份所有工作簿。校验后将打开旧版安装包。":"下载并校验后，可退出旧版并在 macOS 安装器中查看安装进度。"
                guard alert(title,detail,[rollback ? "下载旧版":"下载更新","稍后"])==0 else{return}
                confirmed=true;panel.show()
                panel.stage("正在下载 KongSheets "+v,"等待服务器响应…")
                let meter=DownloadMeter{[weak panel] bytes,size in
                    DispatchQueue.main.async{
                        guard let p=panel,p.heading.stringValue.hasPrefix("正在下载") else{return}
                        p.progress(bytes,size>0 ? size:asset.size)
                    }
                }
                let (tmp,res)=try await URLSession.shared.download(for:URLRequest(url:asset.browser_download_url),delegate:meter)
                try Task.checkCancellation()
                guard (res as? HTTPURLResponse)?.statusCode==200 else{throw Issue.invalid}
                panel.stage("正在校验安装包","正在比对文件大小和 SHA-256…")
                let hash=try await Task.detached{
                    let data=try Data(contentsOf:tmp,options:.mappedIfSafe)
                    guard data.count==asset.size else{throw Issue.integrity}
                    return "sha256:"+SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
                }.value
                try Task.checkCancellation()
                guard hash==asset.digest else{throw Issue.integrity}
                panel.window.orderOut(nil)
                guard alert("安装包已校验","继续将退出 KongSheets，打开 macOS 安装器。请按提示安装到“应用程序”，安装进度与结果在系统窗口中显示。",["退出并安装","取消"])==0 else{return}
                guard app.closeAll(true) else{return}
                let dest=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"-"+asset.name)
                try FileManager.default.moveItem(at:tmp,to:dest)
                panel.stage("正在打开 macOS 安装器","请在安装器中确认并查看进度。")
                panel.cancel.isEnabled=false;panel.show()
                guard NSWorkspace.shared.open(dest) else{throw Issue.open}
                NSApp.terminate(nil)
            }catch{
                let show=manual || confirmed || panel.window.isVisible
                panel.window.orderOut(nil)
                if !Task.isCancelled && show{_=alert("未完成更新",error.localizedDescription)}
            }
        }
    }
}
