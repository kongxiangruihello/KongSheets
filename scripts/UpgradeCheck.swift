import AppKit

@main struct UpgradeCheck{
    static func main()throws{
        let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true).resolvingSymlinksInPath()
        let file=folder.appendingPathComponent("test.dmg")
        let target=folder.appendingPathComponent("KongSheets.app",isDirectory:true)
        let size=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize!
        let version=AppUpdateVersion(CommandLine.arguments[2])!
        let release=AppUpdateRelease(version:version,notes:"",page:file,asset:file,filename:"test.dmg",size:Int64(size),sha256:try UpdateInstallCore.digest(file))
        func prepare()throws->UpdateInstallJob{try AppUpdateInstaller.prepare(file,release:release,target:target,expectedIdentifier:"com.kongoffice.KongSheets",resultURL:folder.appendingPathComponent("Updates/last-install.json"),parentLaunchDate:nil)}
        let rollbackJob=try prepare()
        let transaction=try UpdateInstallCore.install(rollbackJob)
        guard try UpdateInstallCore.inspect(target)==rollbackJob.incoming,try UpdateInstallCore.inspect(transaction.backup)==rollbackJob.original else{fatalError("wrong version")}
        try UpdateInstallCore.rollback(transaction);UpdateInstallCore.finish(transaction)
        guard try UpdateInstallCore.inspect(target)==rollbackJob.original else{fatalError("rollback failed")}
        print("Isolated replacement and rollback verified")
        let job=try prepare()
        precondition(job.id != rollbackJob.id)
        let runner=folder.appendingPathComponent("KongSheetsUpdater")
        try FileManager.default.copyItem(at:target.appendingPathComponent("Contents/Helpers/KongSheetsUpdater"),to:runner)
        try UpdateInstallCore.verifySignature(runner)
        let process=Process();process.executableURL=runner;process.arguments=["--job",job.file.path]
        process.standardOutput=FileHandle.nullDevice;process.standardError=FileHandle.standardError
        try process.run()
        for _ in 0..<80{
            if job.signalled(job.readyFile){return}
            Thread.sleep(forTimeInterval:0.125)
        }
        throw UpdateInstallFailure("Updater handshake failed")
    }
}
