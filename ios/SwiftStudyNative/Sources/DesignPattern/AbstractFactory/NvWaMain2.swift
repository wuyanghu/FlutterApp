//
//  NvWaMain2.swift
//  SwiftStudy
//
//  抽象工厂模式入口：女娲造人。换一个工厂就换一个产品族，客户端代码不用动。
//  例子取自《设计模式之禅》抽象工厂一章（原为 Java），此处转写为 Swift。
//

import Foundation

public class NvWaMain2: NSObject {
    @objc public func main() {
        let factories: [HumanFactoryProtocol] = [MaleFactory(), FemaleFactory()]

        // 同一套调用，只把工厂换掉，产出的就是两个产品族的实例
        for factory in factories {
            let humans = [factory.createYellowHuman(),
                          factory.createWhiteHuman(),
                          factory.createBlackHuman()]
            for human in humans {
                human.getColor()
                human.getSex()
            }
        }
    }
}
