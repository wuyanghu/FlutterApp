//
//  FacadeMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

public class FacadeMain: NSObject {
    @objc public func main(){
        let context = "Hello,It's me"
        let address = "Happy Road No.666"
        let modenPostOffice = ModenPostOffice.init()
        modenPostOffice.sendLetter(context, address)
    }
}
