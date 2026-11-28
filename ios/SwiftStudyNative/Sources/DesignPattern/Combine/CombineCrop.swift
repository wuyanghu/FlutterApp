//
//  CombineCrop.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/30.
//

import Foundation

//抽象类
class CombineCrop {
    var name:String = ""
    var position = ""
    var salary = 0
    
    init(_ name:String,_ position:String,_ salary:Int) {
        self.name = name
        self.position = position
        self.salary = salary
    }
    
    func getInfo() -> String {
        let info = "名称:\(name),职位:\(position),薪水:\(salary)"
        return info
    }
}

class Leaf: CombineCrop {
    
    override init(_ name:String,_ position:String,_ salary:Int) {
        super.init(name, position, salary)
    }
}

class Branch:CombineCrop,IBranch {

    var subordinateList = [CombineCrop]()
    
    override init(_ name:String,_ position:String,_ salary:Int) {
        super.init(name, position, salary)
    }
    
    func add(_ branch: CombineCrop) {
        subordinateList.append(branch)
    }
    
    func getSubordinateInfo() -> [CombineCrop] {
        return subordinateList
    }
}
