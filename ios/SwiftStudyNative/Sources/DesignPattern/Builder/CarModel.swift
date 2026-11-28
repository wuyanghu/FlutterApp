//
//  CarModel.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

protocol ICarModel {
    func start()
    func stop()
    func alarm()
    func engineBoom()
    func run()
}

class CarModel:ICarModel {
    
    var sequence:[String]?
    
    func start() {}
    func stop() {}
    func alarm() {}
    func engineBoom() {}
    
    func run() {
        for actionName in sequence! {
            if actionName == "start" {
                start()
            }else if actionName == "stop"{
                stop()
            }else if actionName == "engine boom"{
                engineBoom()
            }else if actionName == "alarm"{
                alarm()
            }
        }
    }
}

class BenzModel: CarModel {
    override func start() {
        print("奔驰车跑起来是这个样子的......")
    }
    
    override func stop() {
        print("奔驰车应该是这样停车......")
    }
    
    override func alarm() {
        print("奔驰车的喇叭声音时这个样子的......")
    }
    
    override func engineBoom() {
        print("奔驰车的引擎室是这个声音的......")
    }
    
}

class BMWModel: CarModel {
    override func start() {
        print("宝马车跑起来是这个样子的......")
    }
    
    override func stop() {
        print("宝马车应该是这样停车......")
    }
    
    override func alarm() {
        print("宝马车的喇叭声音时这个样子的......")
    }
    
    override func engineBoom() {
        print("宝马车的引擎室是这个声音的......")
    }
    
}
