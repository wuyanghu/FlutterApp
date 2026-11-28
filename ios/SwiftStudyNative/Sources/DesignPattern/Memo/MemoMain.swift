//
//  MemoMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/29.
//

import Foundation

public class MemoMain: NSObject {
    @objc func main() {
        let boy = Boy()
        boy.state = "心情很棒!"

        let caretabker = Caretaker.init()

        print("=====男孩现在的状态======")
        print(boy.state)
        
        caretabker.memento = boy.createMemento()
        boy.changeState()

        print("=====男孩追女孩子后的状态======")
        print(boy.state)
        
        boy.restoreMemento(memento: caretabker.memento!)

        print("=====男孩恢复后的状态======")
        print("\(boy.state)")

    }
}
