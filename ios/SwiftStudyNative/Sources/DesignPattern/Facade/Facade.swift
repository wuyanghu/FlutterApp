//
//  Facade.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

protocol ILetterProcess {
    func writeContext(_ context:String)
    func fillEnvelope(_ address:String)
    func letterInotoEnvelope()
    func sendLetter()

}


class LetterProcessImpl: ILetterProcess {
    func writeContext(_ context: String) {
        print("填写信的内容")
    }
    
    func fillEnvelope(_ address: String) {
        print("填写收件人地址及姓名\(address)")
    }
    
    func letterInotoEnvelope() {
        print("把信放到信封中")
    }
    
    func sendLetter() {
        print("邮递信件")
    }
    
}

class Police {
    func checkLetter(_ letterProcess:ILetterProcess) {
        print("\(letterProcess)信件已经检查过了")
    }
}
