//
//  StateContext.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

class StateContext:ILiftState{
    var openingState:OpenningState!
    var closingState:ClosingState!
    var runningState:RunningState!
    var stoppingState:StoppingState!
    var liftState:LiftState!

    func setUp() {
        openingState = OpenningState.init(self)
        closingState = ClosingState.init(self)
        runningState = RunningState.init(self)
        stoppingState = StoppingState.init(self)
        
        liftState = closingState
    }
    
    func open() {
        liftState.open()
    }
    
    func close() {
        liftState.close()
    }
    
    func run() {
        liftState.run()
    }
    
    func stop() {
        liftState.stop()
    }
}
