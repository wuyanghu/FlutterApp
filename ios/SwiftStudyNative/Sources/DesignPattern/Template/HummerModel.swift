//
//  HummerModel.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

/*
 两个实现类的run（）方法都是完全相同的，那这个run（）方法的实现应该出现在抽象类，不应该在实现类上，抽象是所有子类的共性封装。
 */

class HummerModel {
    func start() {}
    
    func stop() {}
    
    func alarm() {}
    
    func engineBoom() {}
    
    func run() {
        start()
        engineBoom()
        if isAlarm() {
            alarm()
        }
        stop()
    }
    
    func isAlarm() ->Bool{
        return true
    }
    
    func isAlarm(_ isAlarm:Bool) {
        
    }

}

class HummerH1Model: HummerModel {
    override func alarm() {
        print("悍马H1鸣笛......")
    }
    
    override func engineBoom() {
        print("悍马H1引擎声音时这样在......")
    }
    
    override func start() {
        print("悍马H1发动......")
    }
    
    override func stop() {
        print("悍马H1停车......")
    }
    
    override func run() {
        super.run()
    }
    
    override func isAlarm() -> Bool {
        return true
    }

}

class HummerH2Model: HummerModel {
    override func alarm() {
        print("悍马H2鸣笛......")
    }
    
    override func engineBoom() {
        print("悍马H2引擎声音时这样在......")
    }
    
    override func start() {
        print("悍马H2发动......")
    }
    
    override func stop() {
        print("悍马H2停车......")
    }
    
    override func run() {
        super.run()
    }
    
    override func isAlarm() -> Bool {
        return false
    }

}
