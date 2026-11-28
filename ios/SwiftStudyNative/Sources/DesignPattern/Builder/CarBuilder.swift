//
//  CarBuilder.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

class CarBuilder {
    func setSequence(_ sequence:[String]) {}
    
    func getCarModel() -> CarModel? {
        return nil
    }
}

class BenzBuilder: CarBuilder {
    var benz:BenzModel = BenzModel()
    
    override func setSequence(_ sequence: [String]) {
        benz.sequence = sequence
    }
    
    override func getCarModel() -> CarModel? {
        return benz
    }
}

class BMWBuilder: CarBuilder {
    var bmw:BMWModel = BMWModel()
    
    override func setSequence(_ sequence: [String]) {
        bmw.sequence = sequence
    }
    
    override func getCarModel() -> CarModel? {
        return bmw
    }
}
