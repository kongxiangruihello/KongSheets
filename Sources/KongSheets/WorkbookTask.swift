import AppKit
import Core

private final class WorkbookResult<T>{
    var result:Result<T,Error>?
}

// Run file processing away from the UI thread. The modal session protects the
// snapshot against edits while the file is being verified or replaced.
func workbookTask<T>(_ title:String,_ action:@escaping ()throws->T)throws->T{
    let result=WorkbookResult<T>(),done=DispatchSemaphore(value:0)
    DispatchQueue.global(qos:.userInitiated).async{
        result.result=Result{try action()}
        done.signal()
    }
    if done.wait(timeout:.now()+0.08) == .timedOut{
        let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:360,height:96),styleMask:[.titled],backing:.buffered,defer:false)
        let progress=NSProgressIndicator();progress.style = .bar;progress.isIndeterminate=true
        progress.widthAnchor.constraint(equalToConstant:320).isActive=true
        panel.title="KongSheets";display(stack([label(title,14),progress],true),in:panel)
        panel.center();progress.startAnimation(nil)
        let session=NSApp.beginModalSession(for:panel)
        while done.wait(timeout:.now()+0.02) == .timedOut{_=NSApp.runModalSession(session)}
        NSApp.endModalSession(session);progress.stopAnimation(nil);panel.orderOut(nil)
    }
    return try result.result!.get()
}
