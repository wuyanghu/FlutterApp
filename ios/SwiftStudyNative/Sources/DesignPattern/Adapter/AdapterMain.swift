//
//  AdapterMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/3/14.
//

import Foundation

public class AdapterMain: NSObject {
    @objc public func main() {
        let youngGirl = OuterUserInfoAdapter();
        
        for _ in 0...10 {
            youngGirl.getMobileNumber()
        }
        
        for _ in 0...10 {
            youngGirl.getOfficeTelNumber()
        }
        
    }
}
