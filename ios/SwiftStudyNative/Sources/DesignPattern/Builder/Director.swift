//
//  Director.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

class Director {
    var bmwBuilder:BMWBuilder = BMWBuilder()
    var benzBuilder:BenzBuilder = BenzBuilder()
    
    func getDBenzModel() -> BenzModel? {
        benzBuilder.setSequence(["start","stop"])
        return benzBuilder.getCarModel() as? BenzModel
    }
    
    func getCBenzModel() -> BenzModel? {
        benzBuilder.setSequence(["engine boom","start","stop"])
        return benzBuilder.getCarModel() as? BenzModel
    }
    
    func getBBMWModel() -> BMWModel? {
        bmwBuilder.setSequence(["alarm","start","stop"])
        return bmwBuilder.getCarModel() as? BMWModel
    }
    
    func getABMWModel() -> BMWModel? {
        bmwBuilder.setSequence(["start"])
        return bmwBuilder.getCarModel() as? BMWModel
    }
}
