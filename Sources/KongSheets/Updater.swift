import AppKit
import CryptoKit
enum Updater {
    struct Release:Decodable{
        let tag_name:String,assets:[Asset]
        struct Asset:Decodable{let name:String,digest:String?,browser_download_url:URL}
    }
    static func check(_ manual:Bool){
        Task{ @MainActor in
            do{
                let endpoint=URL(string:"https://api.github.com/repos/kongxiangruihello/KongSheets/releases/latest")!
                let (data,response)=try await URLSession.shared.data(from:endpoint)
                guard (response as? HTTPURLResponse)?.statusCode==200 else{throw FailureUpdate.unavailable}
                let release=try JSONDecoder().decode(Release.self,from:data)
                let current=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.4.0"
                let v=String(release.tag_name.dropFirst())
                guard v.compare(current,options:.numeric) == .orderedDescending else{if manual{_=alert("已是最新版本",current)};return}
                let file="KongSheets-"+v+".dmg"
                guard v.range(of:"^[0-9]+[.][0-9]+[.][0-9]+$",options:.regularExpression) != nil,let a=release.assets.first(where:{$0.name==file}),let hash=a.digest,a.browser_download_url.absoluteString=="https://github.com/kongxiangruihello/KongSheets/releases/download/v\(v)/\(file)" else{throw FailureUpdate.unavailable}
                guard alert("发现 KongSheets \(v)","下载并校验后打开安装包。请保存文档、退出旧版，将新版拖入应用程序。",["下载更新","稍后"])==0 else{return}
                let (tmp,res)=try await URLSession.shared.download(from:a.browser_download_url)
                guard (res as? HTTPURLResponse)?.statusCode==200 else{throw FailureUpdate.unavailable}
                let digest=SHA256.hash(data:try Data(contentsOf:tmp)).map{String(format:"%02x",$0)}.joined()
                guard hash=="sha256:"+digest else{_=alert("更新包校验失败，已停止安装");return}
                let dest=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"-"+file)
                try FileManager.default.moveItem(at:tmp,to:dest)
                if !NSWorkspace.shared.open(dest){_=alert("无法打开安装包")}
            }catch{if manual{_=alert("更新服务暂时不可用",error.localizedDescription)}}
        }
    }
    enum FailureUpdate:Error{case unavailable}
}
