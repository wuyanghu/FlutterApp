//
//  Human.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

protocol IHuman {
    func getColor()
    func talk()
    
    func getSex()//非必须实现
}

extension IHuman{
    func getSex(){}
}

class WhiteHuman: IHuman {
    func getColor() {
        print("白色人种的皮肤颜色是白色的!")
    }
    
    func talk() {
        print("白色人种会说话，一般说的都是单字节")
    }
}

class YellowHuman: IHuman {
    func getColor() {
        print("黄色人种的皮肤颜色是黄色的!")
    }
    
    func talk() {
        print("黄色人种会说话，一般说的都是双字节")
    }
}

class BlackHuman: IHuman {
    func getColor() {
        print("黑色人种的皮肤颜色是黑色的!")
    }
    
    func talk() {
        print("黑人会说话，一般人听不懂")
    }
}
