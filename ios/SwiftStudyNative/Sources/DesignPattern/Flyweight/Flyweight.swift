//
//  Flyweight.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/28.
//

import Foundation

class SignInfo {
    //考试科目与地点是固定的
    var infoId:String?//报名人员的ID
    var location:String?//考试地点
    var subject:String?//考试科目
    var postAddress:String?//邮寄地址
}


class SignInfo4Pool:SignInfo{
    var key:String?
    
    init(_ key:String) {
        self.key = key
    }

}

class SignInfoFactory {
    var pool = [String:SignInfo]()
    
    //原理:把科目与考试地点共享
    func getSignInfo(_ key:String) -> SignInfo {
        var result:SignInfo
        
        if (pool[key] == nil) {
            print("\(key)---建立对象，并放置到池中");
            result = SignInfo4Pool.init(key)
            pool[key] = result
        }else{
            result = pool[key]!
            print("\(key)---直接从池中取得")
        }
        return result
    }
}
