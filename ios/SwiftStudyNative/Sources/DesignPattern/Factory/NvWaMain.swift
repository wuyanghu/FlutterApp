//
//  NvWaMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

public class NvWaMain: NSObject {
    @objc public func main(){
        let yinYangLu = HumanFactory()
        
        let whiteHuman = yinYangLu.createHuman(.WhiteHumanType)
        whiteHuman.getColor()
        whiteHuman.getSex()

        let blackHuman = yinYangLu.createHuman(.BlackHumanType)
        blackHuman.getColor()
        blackHuman.getSex()
        
        let yellowHuman = yinYangLu.createHuman(.YellowHumanType)
        yellowHuman.getColor()
        yellowHuman.getSex()
    }
}
