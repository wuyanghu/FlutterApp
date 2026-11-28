//
//  Employee.swift
//  DesignPatternDemo
//
//  Created by wupeng on 2020/3/4.
//  Copyright © 2020 wupeng. All rights reserved.
//

import Foundation

class Employee: NSObject {
    var name:NSString
    var salary:Double
    var sex:NSString
    
    init(_ name:NSString,_ salary:Double,_ sex:NSString) {
        self.name = name
        self.salary = salary
        self.sex = sex
    }
    
    func accept(visitor:IVisitor) {
        
    }
}

class CommonEmployee: Employee {
    var job:NSString = ""
    
    init(_ name: NSString, _ salary: Double, _ sex: NSString,_ job:NSString) {
        super.init( name, salary, sex)
        self.job = job
    }
    
    override func accept(visitor: IVisitor) {
        visitor.visitCommonEmployee(commonEmployee: self)
    }
}

class Manager: Employee {
    var performance:NSString = "" //业绩
    
    init(_ name: NSString,_ salary: Double, _ sex: NSString,_ performance:NSString) {
        super.init( name, salary, sex)
        self.performance = performance
    }
    
    override func accept(visitor: IVisitor) {
        visitor.visitManager(manager: self)
    }
}
