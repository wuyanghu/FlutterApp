//
//  State.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

protocol ILiftState {
    func open()
    func close()
    func run()
    func stop()
}

class LiftState : ILiftState{
    weak var stateContext:StateContext?

    init(_ context:StateContext) {
        self.stateContext = context
    }
    
    func open() {}
    
    func close() {}
    
    func run() {}
    
    func stop() {}
    
}


class ClosingState: LiftState {
    override func open() {
        stateContext?.liftState = self.stateContext?.openingState
        stateContext?.open()
    }
    
    override func close() {
        print("电梯门关闭")
    }
    
    override func run() {
        stateContext?.liftState = self.stateContext?.runningState
        stateContext?.run()
    }
    
    override func stop() {
        stateContext?.liftState = self.stateContext?.stoppingState
        stateContext?.stop()
    }
}

class OpenningState: LiftState {
    override func open() {
        print("电梯门开启")
    }
    
    override func close() {
        stateContext?.liftState = self.stateContext?.closingState
        stateContext?.close()
    }
    
    override func run() {}
    
    override func stop() {}
}

class StoppingState: LiftState {
    override func open() {
        stateContext?.liftState = self.stateContext?.openingState
        stateContext?.open()
    }
    
    override func close() {}
    
    override func run() {
        stateContext?.liftState = self.stateContext?.runningState
        stateContext?.run()
    }
    
    override func stop() {
        print("电梯停止")
    }
}

class RunningState: LiftState {
    override func open() {}
    
    override func close() {}
    
    override func run() {
        print("电梯运行")
    }
    
    override func stop() {
        stateContext?.liftState = self.stateContext?.stoppingState
        stateContext?.stop()
    }
}
