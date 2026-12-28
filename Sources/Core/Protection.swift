import Foundation

extension Sheet{
    public var protected:Bool{
        guard let p=protection else{return false}
        return ["1","true","on"].contains(p["sheet"] ?? "")
    }
    public var externalLock:Bool{
        protection?["password"] != nil || protection?["hashValue"] != nil
    }
    public func locked(_ key:String)->Bool{protected && cells[key]?.unlocked != true}
    var protectionXML:String{
        guard let attributes=protection else{return ""}
        let fields=attributes.keys.sorted().filter{key in
            !key.isEmpty && key.utf8.allSatisfy{(65...90).contains($0) || (97...122).contains($0)}
        }.map{$0+"=\""+xml(attributes[$0]!)+"\""}
        return "<sheetProtection "+fields.joined(separator:" ")+"/>"
    }
    public mutating func setProtection(_ active:Bool)throws{
        guard !externalLock else{throw Failure("请在原软件中管理受密码保护的工作表。")}
        protection=active ? ["sheet":"1","objects":"1","scenarios":"1"]:nil
    }
}
extension Book{
    public func checkProtection(_ next:Book,key:String?=nil)throws{
        for old in sheets where old.protected{
            guard let new=next.sheets.first(where:{$0.name==old.name}),
                  new.protection==old.protection,old.geometry==new.geometry,
                  old.sparks==new.sparks,old.rules==new.rules,old.charts==new.charts,old.pictures==new.pictures else{
                throw Failure("请先解除「"+old.name+"」的工作表保护。")
            }
            func check(_ address:String)throws{
                let before=old.cells[address],after=new.cells[address]
                if before != after && (before?.unlocked != true || after?.unlocked != true){
                    throw Failure(old.name+" · "+address+" 已锁定，未写入本次更改。")
                }
            }
            if let key=key{try check(key)}
            else{
                for address in old.cells.keys{try check(address)}
                for address in new.cells.keys where old.cells[address]==nil{try check(address)}
            }
        }
    }
}
