//
//  MediatorMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/30.
//

import Foundation

public class MediatorMain: NSObject {
    @objc func main() {
        let mediator = Mediator()
        mediator.setUp()
        mediator.main()
    }
}
