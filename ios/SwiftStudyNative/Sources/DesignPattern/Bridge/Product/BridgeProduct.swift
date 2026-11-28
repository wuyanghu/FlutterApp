//
//  BridgeProduct.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation

protocol IProduct {
    func beProducted()
    func beSelled()
}

class BridgeProduct:IProduct {
    func beProducted() {}
    func beSelled() {}
}

class HouseProduct: BridgeProduct {
    override func beSelled() {
        print("生产出的房子卖出去了")
    }

    override func beProducted() {
        print("生产出的房子是这样的")
    }
}

class IPodProduct: BridgeProduct {
    override func beSelled() {
        print("生产出IPod卖出去了")
    }

    override func beProducted() {
        print("生产出IPod是这样的")
    }
}

class ClothesProduct: BridgeProduct {
    override func beSelled() {
        print("生产出的衣服卖出去了")
    }

    override func beProducted() {
        print("生产出的衣服是这样的")
    }
}
