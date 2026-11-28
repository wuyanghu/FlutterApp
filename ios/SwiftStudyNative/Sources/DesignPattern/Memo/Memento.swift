//
//  Memento.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/29.
//

import Foundation

class Memento {
    var stateMenento:String
    
    init(_ state:String) {
        stateMenento = state
    }
}


class Caretaker {
    var memento:Memento?
    
}
