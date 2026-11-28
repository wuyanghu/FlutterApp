//
//  ObserverMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/3/11.
//

import Foundation

public class ObserverMain: NSObject {
    @objc func main() {
        let lisi = Lisi()
        let wangsi = WangSi()
        let liusi = LiuSi()
        
        let hanfeiZi = HanFeiZi()
        hanfeiZi.addObserver(lisi)
        hanfeiZi.addObserver(wangsi)
        hanfeiZi.addObserver(liusi)
        
        hanfeiZi.haveBreakfast()
        hanfeiZi.haveFun()

    }
}
