import AppKit
import Core
import UniformTypeIdentifiers

final class PictureView:NSView{
    weak var editor:Editor?
    var index=0,initial=NSRect.zero,origin=NSPoint.zero,resizing=false
    var picture:SheetPicture?,image:NSImage?
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    override func becomeFirstResponder()->Bool{needsDisplay=true;return true}
    override func resignFirstResponder()->Bool{needsDisplay=true;return true}
    override func draw(_ dirtyRect:NSRect){
        image?.draw(in:bounds,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        if window?.firstResponder===self{
            green.setStroke();NSBezierPath(rect:bounds.insetBy(dx:1,dy:1)).stroke()
            green.setFill();NSRect(x:bounds.maxX-12,y:bounds.maxY-12,width:12,height:12).fill()
        }
    }
    override func mouseDown(with event:NSEvent){
        window?.makeFirstResponder(self)
        origin=event.locationInWindow;initial=frame
        let p=convert(origin,from:nil);resizing=p.x>bounds.maxX-16 && p.y>bounds.maxY-16
    }
    override func mouseDragged(with event:NSEvent){
        let dx=event.locationInWindow.x-origin.x,dy=origin.y-event.locationInWindow.y
        if resizing{
            let ratio=initial.height/max(1,initial.width)
            let w=min(min(10000,10000/ratio),max(24,initial.width+dx))
            setFrameSize(NSSize(width:w.rounded(),height:max(1,(w*ratio).rounded())))
        }else{setFrameOrigin(NSPoint(x:max(52,min(200052,initial.minX+dx)).rounded(),y:max(28,min(40000028,initial.minY+dy)).rounded()))}
        needsDisplay=true
    }
    override func mouseUp(with event:NSEvent){
        guard var p=picture,frame != initial else{return}
        p.x=Int(frame.minX);p.y=Int(frame.minY);p.width=Int(frame.width);p.height=Int(frame.height)
        editor?.modify{$0.pictures?[index]=p}
    }
    override func keyDown(with event:NSEvent){
        if [51,117].contains(event.keyCode){removeImage(nil)}else{super.keyDown(with:event)}
    }
    override func menu(for event:NSEvent)->NSMenu?{
        let m=NSMenu()
        m.addItem(ActionItem("复制图片"){[weak self] in
            if let image=self?.image{let p=NSPasteboard.general;p.clearContents();p.writeObjects([image])}
        })
        m.addItem(ActionItem("图片另存为…"){[weak self] in
            guard let data=self?.picture?.data else{return}
            let panel=NSSavePanel();panel.allowedContentTypes=data.first==137 ? [.png]:[.jpeg]
            if panel.runModal() == .OK,let url=panel.url{
                do{try data.write(to:url,options:.atomic)}catch{_=alert("保存失败",error.localizedDescription)}
            }
        })
        m.addItem(withTitle:"删除图片",action:#selector(removeImage(_:)),keyEquivalent:"").target=self;return m
    }
    @objc func removeImage(_ sender:Any?){
        guard let e=editor else{return}
        e.window.makeFirstResponder(e.grid)
        e.modify{s in s.pictures?.remove(at:index);if s.pictures?.isEmpty==true{s.pictures=nil}}
    }
}
extension Editor{
    func insertPicture(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.png,.jpeg]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{
            let data=try Data(contentsOf:url)
            guard data.count<=12*1024*1024,(sheet.pictures?.count ?? 0)<100,let image=NSImage(data:data),image.size.width>0,image.size.height>0 else{throw Failure("请使用 12 MB 以内的 PNG 或 JPEG，每表最多 100 张。")}
            let b=grid.box(grid.area),factor=min(1,420/image.size.width,350/image.size.height)
            let p=SheetPicture(data,Int(b.minX),Int(b.minY),max(1,Int(image.size.width*factor)),max(1,Int(image.size.height*factor)))
            modify{$0.pictures=($0.pictures ?? [])+[p]}
            window.makeFirstResponder(pictureViews.last)
        }catch{_=alert("无法插入图片",error.localizedDescription)}
    }
    func syncPictures(){
        let pics=sheet.pictures ?? []
        while pictureViews.count>pics.count{pictureViews.removeLast().removeFromSuperview()}
        for (i,p) in pics.enumerated(){
            if i==pictureViews.count{
                let view=PictureView(frame:.zero);view.editor=self;view.index=i
                view.toolTip="拖动移动 · 拖右下角缩放 · Delete 删除"
                grid.addSubview(view);pictureViews.append(view)
            }
            let view=pictureViews[i]
            if view.picture?.data != p.data{view.image=NSImage(data:p.data)}
            view.picture=p;view.frame=NSRect(x:p.x,y:p.y,width:p.width,height:p.height);view.needsDisplay=true
        }
    }
}
