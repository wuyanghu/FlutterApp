//
//  Strategy.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

protocol IStrategy {
    func operate()
}

class BackDoor: IStrategy {
    func operate() {
        print("找乔国老帮忙，让吴国太给孙权施加压力")
    }
}

class BlockEnemy: IStrategy {
    func operate() {
        print("孙夫人断后，挡住追兵")
    }
}

class GivenGreenLight: IStrategy {
    func operate() {
        print("求吴国太开绿灯,放行!")
    }
}
