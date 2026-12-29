import Foundation

enum Updater{
    static func testProgress()throws{
        let progress=AppUpdateProgress(received:256,expected:1024)
        let base="https://github.com/kongxiangruihello/KongSheets/releases"
        let digest=String(repeating:"0",count:64)
        let json="""
        {"tag_name":"v1.10.0","draft":false,"prerelease":false,"html_url":"\(base)/tag/v1.10.0","assets":[{"state":"uploaded","name":"KongSheets-1.10.0.dmg","size":1024,"digest":"sha256:\(digest)","browser_download_url":"\(base)/download/v1.10.0/KongSheets-1.10.0.dmg"}]}
        """
        let release=try AppUpdateRelease.decode(Data(json.utf8))
        guard progress.fraction==0.25,progress.label.contains("25%"),release.version>AppUpdateVersion("1.3.0")!,
              (try? AppUpdateRelease.decode(Data(json.replacingOccurrences(of:"github.com",with:"example.org").utf8)))==nil,
              (try? AppUpdateRelease.decode(Data(json.replacingOccurrences(of:".dmg",with:".pkg").utf8)))==nil
        else{throw UpdateError(message:"更新源或进度检查失败")}
    }
}
