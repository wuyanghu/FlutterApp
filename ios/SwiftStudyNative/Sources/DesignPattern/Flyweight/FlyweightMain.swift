//
//  FlyweightMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/28.
//

import Foundation

public class FlyweightMain: NSObject {
    @objc func main() {
        let signInfoFactory = SignInfoFactory()
        
        for i in 0..<4 {
            let subject = "科目\(i)"
            for j in 0..<30 {
                let key = "\(subject)考试地点\(j)"
                signInfoFactory.getSignInfo(key)
            }
        }
        
        //所有考生的考场和地点就120个
        let signInfo = signInfoFactory.getSignInfo("科目1考试地点1")
        
    }
}
