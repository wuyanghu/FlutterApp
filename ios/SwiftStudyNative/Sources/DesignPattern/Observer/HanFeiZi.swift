//
//  File.swift
//  DesignPattern
//
//  Created by wupeng on 2020/3/11.
//

import Foundation

protocol Observer {//观察者接口
    func update(_ context:String)
}

protocol Observable {//被观察者接口
    func addObserver(_ server:Observer)
    func deleteObserver(_ server:Observer)
    func notifyObservers(_ context:String)
}

class HanFeiZi: NSObject,Observable{
    var observerList:[Observer] = [Observer]()

    func addObserver(_ server: Observer) {
        observerList.append(server)
    }
    
    func deleteObserver(_ server: Observer) {
        observerList.remove(at: 0)
    }
    
    func notifyObservers(_ context: String) {
        for observer in observerList {
            observer.update(context)
        }
    }
    
    func haveBreakfast() {
        print("韩非子:开始吃饭了")
        self.notifyObservers("韩非子在吃饭")
    }
    
    func haveFun() {
        print("韩非子:开始娱乐了")
        self.notifyObservers("韩非子在娱乐")
    }
    
}
