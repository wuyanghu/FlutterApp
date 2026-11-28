//
//  StrategyMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

public class StrategyMain: NSObject {
    
    @objc public func main() {
        let strategys:[IStrategy] = [BackDoor.init(),GivenGreenLight(),BlockEnemy()]
        for strategy in strategys {
            strategy.operate()
        }
//        
//        var context = StrategyContext.init(BackDoor.init())
//        context.operate()
//
//        context = StrategyContext.init(GivenGreenLight.init())
//        context.operate()
//        
//        context = StrategyContext.init(BlockEnemy.init())
//        context.operate()
//        
    }
}
