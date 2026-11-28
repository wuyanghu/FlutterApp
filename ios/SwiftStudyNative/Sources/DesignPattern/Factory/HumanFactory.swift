//
//  HumanFactory.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

enum HumanType:NSInteger {
    case BlackHumanType
    case YellowHumanType
    case WhiteHumanType
}

protocol AbstractHumanFactory {
    func createHuman(_ type:HumanType) -> IHuman
}

class HumanFactory:AbstractHumanFactory{
    func createHuman(_ type:HumanType) -> IHuman{
        switch type {
        case .BlackHumanType:
            return BlackHuman()
        case .YellowHumanType:
            return YellowHuman()
        case .WhiteHumanType:
            return WhiteHuman()
        }
    }
}
