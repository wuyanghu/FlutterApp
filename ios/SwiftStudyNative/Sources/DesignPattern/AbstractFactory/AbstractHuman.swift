//
//  AbstractHuman.swift
//  SwiftStudy
//
//  抽象工厂模式的产品族抽象：同一套产品定义（肤色）下再分性别两个族。
//

import Foundation

protocol Human {
    func getColor()
    func talk()

    func getSex()//由子类覆写
}

class AbstractYellowHuman: Human {
    func getColor() {
        print("黄色人种的皮肤颜色是黄色的!")
    }

    func talk() {
        print("黄色人种会说话，一般说的都是双字节")
    }

    func getSex() {}
}

class MaleYellowHuman: AbstractYellowHuman {
    override func getSex() {
        print("黄人男性")
    }
}

class FemaleYellowHuman: AbstractYellowHuman {
    override func getSex() {
        print("黄人女性")
    }
}

class AbstractWhiteHuman: Human {
    func getColor() {
        print("白色人种的皮肤颜色是白色的!")
    }

    func talk() {
        print("白色人种会说话，一般说的都是单字节")
    }

    func getSex() {}
}

class MaleWhiteHuman: AbstractWhiteHuman {
    override func getSex() {
        print("白人男性")
    }
}

class FemaleWhiteHuman: AbstractWhiteHuman {
    override func getSex() {
        print("白人女性")
    }
}

class AbstractBlackHuman: Human {
    func getColor() {
        print("黑色人种的皮肤颜色是黑色的!")
    }

    func talk() {
        print("黑人会说话，一般人听不懂")
    }

    func getSex() {}
}

class MaleBlackHuman: AbstractBlackHuman {
    override func getSex() {
        print("黑人男性")
    }
}

class FemaleBlackHuman: AbstractBlackHuman {
    override func getSex() {
        print("黑人女性")
    }
}
