//
//  StrategyContext.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

class StrategyContext {
    var _strategy:IStrategy
    
    init(_ strategy:IStrategy) {
        _strategy = strategy
    }
    
    func operate() {
        _strategy.operate()
    }
}
