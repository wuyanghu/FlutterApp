//
//  Prototype.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/20.
//

import Foundation

class AdvTemplate {
    var advSubject:String
    var advContext:String
    
    public init() {
        advSubject = "XX银行国庆信用卡抽奖活动";
        advContext = "国庆抽奖活动通知:只要刷卡就送你一百万";
    }
}

protocol Copyable: class {
    func copy() -> Copyable
}

class Mail:Copyable {
    
    var receiver:String?
    var subject:String?
    var appellation:String?
    var contxt:String?
    var tail:String?
    
    init() {
        
    }
    
    init(_ advTemplate:AdvTemplate) {
        contxt = advTemplate.advContext
        subject = advTemplate.advSubject
    }
    
    func copy() -> Copyable {
        let mail = Mail.init()
        mail.receiver = self.receiver
        mail.subject = self.subject
        mail.appellation = self.appellation
        mail.contxt = self.contxt
        mail.tail = self.tail
        
        return mail
    }
    
}
