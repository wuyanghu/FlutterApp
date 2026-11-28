//
//  OuterUser.swift
//  WPBase
//
//  Created by wupeng on 2020/3/14.
//

import Foundation

protocol IOuterUser {
    func getUserBaseInfo() -> NSDictionary
    func getUserOfficeInfo() -> NSDictionary
    func getUserHomeInfo() -> NSDictionary
}

public class OuterUserSwift: NSObject {
    
    public func getUserBaseInfo() -> NSDictionary {
        let baesInfoMap = NSMutableDictionary.init()
        baesInfoMap.setValue("这个员工叫混世魔王", forKey: "userName")
        baesInfoMap.setValue("这个员工电话是", forKey: "mobileNumer")
        return baesInfoMap
    }
        
    func getUserHomeInfo() -> NSDictionary {
        let homeInfoMap = NSMutableDictionary.init()
        homeInfoMap.setValue("员工的家庭电话是", forKey: "homeTelNumber")
        homeInfoMap.setValue("员工的家庭地址是", forKey: "homeAddress")
        return homeInfoMap
    }

    func getUserOfficeInfo() -> NSDictionary {
        let officeInfoMap = NSMutableDictionary.init()
        officeInfoMap.setValue("这个人的职位是BOSS", forKey: "jobPosition")
        officeInfoMap.setValue("员工的办公室电话是", forKey: "officeTelNumber")
        return officeInfoMap
    }
}
