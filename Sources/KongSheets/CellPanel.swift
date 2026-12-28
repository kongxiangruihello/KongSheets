import AppKit
import Core

extension App{
    @objc func formatCells(_ sender:Any?){editor?.formatPanel()}
    @objc func pageLayout(_ sender:Any?){editor?.togglePages()}
    @objc func repeatPainter(_ sender:Any?){editor?.paintStyle(true)}
}

extension Editor{
    func togglePages(){
        window.makeFirstResponder(grid);commit()
        pageMode.toggle();updatePages()
        if pageMode{status.stringValue="蓝框标记表格分页 · \(grid.sheetPages.count) 页 · ⌘P 查看完整打印效果"}
        else{info()}
    }
    func updatePages(){
        grid.sheetPages=[];grid.needsDisplay=true
        guard pageMode else{return}
        do{
            var rows=TextRows(),copy=sheet
            copy.geometry=rows.layout(sheet,calc,printing:true)
            let settings=copy.printing ?? PrintLayout()
            let plan=try PagePlan(copy,settings)
            for page in plan.pages{
                var r=page.rows[0]
                if settings.repeatTop,r==plan.pages.first?.rows.first,page.rows.count>1,
                   page.rows[1] != plan.pages.first?.rows.dropFirst().first{r=page.rows[1]}
                grid.sheetPages.append(Span(r,page.columns[0],page.rows.last!,page.columns.last!))
            }
        }catch{pageMode=false;_=alert("无法显示分页",error.localizedDescription)}
    }
    func formatPanel(){
        window.makeFirstResponder(grid);commit()
        let sample=sheet.cells[grid.key] ?? Cell()
        func picker(_ options:[String])->NSPopUpButton{
            let p=NSPopUpButton()
            p.addItems(withTitles:["保持原样"]+options)
            p.widthAnchor.constraint(equalToConstant:153).isActive=true
            return p
        }
        func row(_ name:String,_ a:NSView,_ other:String,_ b:NSView)->NSStackView{
            let left=label(name),right=label(other)
            for v in [left,right]{v.widthAnchor.constraint(equalToConstant:55).isActive=true}
            return stack([left,a,right,b])
        }
        let fonts=["系统默认","苹方","宋体","黑体","楷体","Helvetica","Times New Roman","Menlo"]
        let faces:[String?]=[nil,"PingFangSC-Regular","STSong","STHeitiSC-Light","STKaiti","Helvetica","TimesNewRomanPSMT","Menlo-Regular"]
        let sizes=[8,9,10,11,12,13,14,15,16,18,20,22,24,26,28,32,36,48,60,72]
        let face=picker(fonts),size=picker(sizes.map{String($0)})
        let ink=picker(["自动","墨黑","松绿","靛蓝","朱红","紫藤","白色"])
        let fill=picker(["无底色","青玉","浅蓝","杏黄","浅红","淡紫","松绿"])
        let foreground:[String?]=[nil,"101918","216B52","1C5490","AB382C","81439B","FFFFFF"]
        let backgrounds:[String?]=[nil,"D5F2E4","DBEAFE","FFF2BB","FFDAD6","EEE4FF","216B52"]
        let horizontal=picker(["常规","靠左","居中","靠右"]),vertical=picker(["默认","顶端","居中","底端"])
        let wrap=picker(["自动换行","取消自动换行"]),indent=picker((0...12).map{String($0)})
        let line=picker(["无边框","细线","中线","粗线","双线","虚线"])
        let underline=picker(["无","单线","双线"]),bold=picker(["常规","粗体"]),italic=picker(["常规","斜体"])
        let strike=picker(["无","删除线"])
        let formats=["常规","#,##0.00","0.00","0.00%","¥#,##0.00","000000","yyyy-mm-dd","yyyy年mm月dd日","yyyy-mm"]
        let numberStyle=picker(formats)
        let code=entry("自定义数字格式（选填）")
        let sampleText=label("当前格  ·  \(sample.face ?? "系统默认")  \(sample.size ?? 12) pt    "+String(sample.formatted(calc.display(grid.key)).prefix(22)).replacingOccurrences(of:"\n",with:" "),12)
        sampleText.textColor=green
        let views:[NSView]=[sampleText,NSBox.separator(),
            row("字体",face,"字号",size),row("字重",bold,"字形",italic),row("下划线",underline,"删除线",strike),
            row("字色",ink,"底色",fill),NSBox.separator(),
            row("水平",horizontal,"垂直",vertical),row("换行",wrap,"缩进",indent),
            row("四边框",line,"数字",numberStyle),stack([label("自定义代码"),code])]
        guard dialog("单元格格式 · "+grid.area.ref,"只应用修改过的项目。自定义代码优先于数字预设。",views,"应用")==0 else{return}
        let custom=code.stringValue
        guard custom.utf16.count<=255 else{_=alert("格式代码过长");return}
        let controls=[face,size,ink,fill,horizontal,vertical,wrap,indent,line,underline,bold,italic,strike,numberStyle]
        let selected=Dictionary(uniqueKeysWithValues:controls.map{(ObjectIdentifier($0),$0.indexOfSelectedItem)})
        if custom.isEmpty && !selected.values.contains(where:{$0>0}){return}
        style{v in
            func choice(_ p:NSPopUpButton,_ use:(Int)->Void){
                let i=selected[ObjectIdentifier(p)] ?? 0
                if i>0{use(i-1)}
            }
            choice(face){v.face=faces[$0]}
            choice(size){v.size=sizes[$0]==12 ? nil:sizes[$0]}
            choice(ink){v.ink=foreground[$0]}
            choice(fill){i in v.style &= 3;v.fill=backgrounds[i];if i==1{v.style |= 4;v.fill=nil}}
            choice(horizontal){v.alignment=[nil,"left","center","right"][$0]}
            choice(vertical){v.vertical=[nil,"top","center","bottom"][$0]}
            choice(indent){v.indent=$0==0 ? nil:$0}
            choice(wrap){v.wrap=$0==0 ? true:nil}
            choice(bold){v.style=(v.style & ~1) | $0}
            choice(italic){v.style=(v.style & ~2) | ($0*2)}
            choice(underline){v.underline=[nil,"single","double"][$0]}
            choice(strike){v.strike=$0==0 ? nil:true}
            choice(line){i in
                v.edges=nil;v.border=nil
                if i>0{
                    let edge=Edge(["thin","medium","thick","double","dashed"][i-1],"216B52")
                    v.edges=Dictionary(uniqueKeysWithValues:["top","bottom","left","right"].map{($0,edge)})
                }
            }
            choice(numberStyle){v.kind=nil;v.formatCode=$0==0 ? nil:formats[$0]}
            if !custom.isEmpty{v.kind=nil;v.formatCode=custom}
        }
    }
}
