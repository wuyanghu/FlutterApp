//
//  ICombine.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/30.
//

import Foundation

protocol ICombineCrop {
    func getInfo() -> String
}

protocol ILeaf:ICombineCrop {

}

protocol IBranch:ICombineCrop {
    func add(_ crop:CombineCrop)
    func getSubordinateInfo() -> [CombineCrop]
}
