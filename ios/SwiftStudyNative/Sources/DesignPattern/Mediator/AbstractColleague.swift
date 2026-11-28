//
//  AbstractColleague.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/30.
//

import Foundation

class AbstractColleague {
    weak var mediator:AbstractMediator?
    
    init(_ mediator:AbstractMediator) {
        self.mediator = mediator
    }
}

class Purchase: AbstractColleague {
    
    override init(_ mediator: AbstractMediator) {
        super.init(mediator)
    }
    
    func buyIBMcomputer(number:Int) {
        mediator!.execute("purchase.buy", [number])
    }
    
    func refuseBuyIBM() {
        print("不再采购IBM电脑")
    }
}


class Sale: AbstractColleague {
    
    func sellIBMComputer(_ number:Int) {
        mediator!.execute("sale.sell", [number])
        print("销售IBM电脑\(number)台")
    }
    
    func getSaleStatus() -> Int{
        let saleStatus = arc4random()%100
        print("IBM 电脑的销售情况为:\(saleStatus)")
        return Int(saleStatus)
    }

    func offSale() {
        mediator!.execute("sale.offsell", [])
    }
}


class Stock: AbstractColleague {
    var COMPUTER_NUMBER:Int
    
    override init(_ mediator: AbstractMediator) {
        COMPUTER_NUMBER = 100
        super.init(mediator)
    }
   
    func increase(_ number:Int) {
        COMPUTER_NUMBER += number;
        print("库存数量为:\(COMPUTER_NUMBER)")
    }
    
    func decrease(_ number:Int) {
        COMPUTER_NUMBER -= number;
        print("库存数量为:\(COMPUTER_NUMBER)")
    }
    
    func getStockNumber() -> Int {
        return COMPUTER_NUMBER
    }
    
    func clearStock() {
        print("清理存货数量为:\(COMPUTER_NUMBER)")
        mediator!.execute("stock.clear", [0])
    }
    
}
