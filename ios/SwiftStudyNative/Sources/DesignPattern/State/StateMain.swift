//
//  StateMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

public class StateMain: NSObject {
    @objc public func main(){
        let context = StateContext.init()
        context.setUp()
        
        context.open()
        context.close()
        context.run()
        context.stop()
    }
}


//不使用设计模式
class StateNormal:ILiftState {
    enum stateTypeEnum {
        case run
        case stop
        case close
        case open
    }
    var stateType:stateTypeEnum = .close
    
    func open() {
        print("电梯门开启")
        if (stateType == .close || stateType == .stop) {
            stateType = .open;
            self.openWithoutLogic()
        }
    }
    
    func close() {
        if (stateType == .open) {
            stateType = .close;
            self.closeWithoutLogic()
        }
    }
    
    func run() {
        print("电梯运行")
        if (stateType == .close || stateType == .stop) {
            stateType = .run
            self.runWithoutLogic()
        }
    }
    
    func stop() {
        if (stateType == .close || stateType == .run) {
            stateType = .stop;
            self.stopWithoutLogic()
        }
    }

    //纯粹的电梯关门，不考虑实际的逻辑
    func closeWithoutLogic() {
        print("电梯门关闭...")
    }
    
    //纯粹的电梯开门，不考虑任何条件
    func openWithoutLogic() {
        print("电梯门开启...")
    }
    
    func runWithoutLogic() {
        print("电梯上下运行起来...")
    }
    
    func stopWithoutLogic() {
        print("电梯停止了...")
    }
}
