//
//  PrototypeMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

public class PrototypeMain: NSObject {
    @objc public func main(){
        
        let mail = Mail.init(AdvTemplate.init())
        mail.tail = "XX银行版权所有"

        var i = 0
        while (i<6) {
            let cloneMail = mail.copy() as! Mail
            cloneMail.appellation = "\(i)先生(女士)"
            cloneMail.receiver = "\(i) @.com"
            sendMail(cloneMail)
            i += 1
        }
    }
    
    func sendMail(_ mail:Mail) {
        print("标题:\(mail.subject ?? ""),收件人:\(mail.receiver ?? ""),发送成功")
    }
    
    func getRandString(_ maxLength:Int) -> String {
        let source = "abcdefghijklmnopqrskuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return source
    }

}
