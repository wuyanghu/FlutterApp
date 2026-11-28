//
//  OuterUserInfoAdapter.swift
//  WPBase
//
//  Created by wupeng on 2020/3/14.
//

import Foundation

protocol IUserInfo {
    func getUserName() -> NSString
    func getHomeAddress() -> NSString
    func getMobileNumber() -> NSString
    func getOfficeTelNumber() -> NSString
    func getJobPosition() -> NSString
    func getHomeTelNumber() -> NSString
}

class OuterUserInfoAdapter: OuterUserSwift,IUserInfo {
    var baseInfo:NSDictionary = NSDictionary.init()
    var homeInfo:NSDictionary = NSDictionary.init()
    var officeInfo:NSDictionary = NSDictionary.init()

    override init() {
        super.init()
        baseInfo = super.getUserBaseInfo()
        homeInfo = super.getUserHomeInfo()
        officeInfo = super.getUserOfficeInfo()
    }
    
    func getHomeAddress() -> NSString {
        let homeAddress = self.homeInfo["homeAddress"];
        print(homeAddress!)
        return homeAddress as! NSString;
    }
    
    func getHomeTelNumber() -> NSString {
        let homeTelNumber = self.homeInfo["homeTelNumber"];
        print(homeTelNumber!)
        return homeTelNumber as! NSString;
    }
    
    func getJobPosition() -> NSString {
        let jobPosition = self.officeInfo["jobPosition"];
        print(jobPosition!)
        return jobPosition as! NSString;
    }
    
    func getMobileNumber() -> NSString {
        let mobileNumer = self.baseInfo["mobileNumer"];
        print(mobileNumer!)
        return mobileNumer as! NSString;
    }
    
    func getOfficeTelNumber() -> NSString {
        let officeTelNumber = self.officeInfo["officeTelNumber"];
        print(officeTelNumber!)
        return officeTelNumber as! NSString;
    }
    
    func getUserName() -> NSString {
        let userName = self.baseInfo["userName"]
        print(userName!)
        return userName as! NSString;
    }
    
}
