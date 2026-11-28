//
//  AbstractHumanFactory.swift
//  SwiftStudy
//
//  抽象工厂模式：一个工厂负责一个产品族（性别），族内三种肤色由工厂各自实现。
//

import Foundation

protocol HumanFactoryProtocol {
    func createYellowHuman() -> Human
    func createWhiteHuman() -> Human
    func createBlackHuman() -> Human
}

class MaleFactory: HumanFactoryProtocol {
    func createYellowHuman() -> Human {
        return MaleYellowHuman()
    }

    func createWhiteHuman() -> Human {
        return MaleWhiteHuman()
    }

    func createBlackHuman() -> Human {
        return MaleBlackHuman()
    }
}

class FemaleFactory: HumanFactoryProtocol {
    func createYellowHuman() -> Human {
        return FemaleYellowHuman()
    }

    func createWhiteHuman() -> Human {
        return FemaleWhiteHuman()
    }

    func createBlackHuman() -> Human {
        return FemaleBlackHuman()
    }
}
