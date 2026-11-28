//
//  Crop.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

protocol ICrop {
    func makeMoney()
}

class Crop : ICrop{
    var _product:BridgeProduct
    
    init(_ product:BridgeProduct) {
        _product = product
    }
    
    func makeMoney() {}
}

class IPodCorp: Crop {
    
    override init(_ product: BridgeProduct) {
        super.init(product)
    }
    
    override func makeMoney() {
        print("IPod赚钱啊")
    }
}

class HouseCorp: Crop {
    
    override init(_ product: BridgeProduct) {
        super.init(product)
    }
    
    override func makeMoney() {
        print("房地产公司赚大钱了")
    }
}

class ClothesCorp: Crop {
    
    override init(_ product: BridgeProduct) {
        super.init(product)
    }
    
    override func makeMoney() {
        print("服装公司赚小钱了")
    }
}
