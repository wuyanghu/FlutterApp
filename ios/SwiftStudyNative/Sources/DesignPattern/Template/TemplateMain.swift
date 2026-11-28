//
//  TemplateMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

public class TemplateMain: NSObject {
    @objc public func main(){
        let h1 = HummerH1Model.init()
        h1.run()
        
        let h2 = HummerH2Model.init()
        h2.run()
    }
}
