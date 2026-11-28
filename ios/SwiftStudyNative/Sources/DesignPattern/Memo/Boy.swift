//
//  Boy.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/29.
//

import Foundation

class Boy {
    var state:String
    
    init() {
        state = ""
    }
    
    func changeState() {
        state = "心情可能很不好"
    }
    //恢复一个备份
    func restoreMemento(memento:Memento)  {
        state = memento.stateMenento
    }
    //保留一个备份
    func createMemento() -> Memento {
        return Memento.init(state)
    }

}
