//
//  AbstractMediator.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/30.
//

import Foundation

class AbstractMediator {
    func execute(_ str:String,_ objects:[Int]){}
}

class Mediator: AbstractMediator {
    var purchase:Purchase?
    var sale:Sale?
    var stock:Stock?
    
    func setUp() {
        purchase = Purchase.init(self)
        sale = Sale.init(self)
        stock = Stock.init(self)
    }
    
    //相当于模块调用中间
    override func execute(_ str: String, _ objects: [Int]) {
        if str == "purchase.buy" {
            buyIBMcomputer(objects.first!)
        }else if str == "sale.sell"{
            sellIBMComputer(objects.first!)
        }else if str == "sale.offsell"{
            offSale()
        }else if str == "stock.clear"{
            clearStock()
        }
    }
    
    func buyIBMcomputer(_ number:Int) {
        if let saleStatus = sale?.getSaleStatus(),saleStatus>80 {
            print("采购IBM电脑:\(number)台")
            stock?.increase(number)
        }else{
            let buyNumber = number/2
            print("采购IBM电脑:\(buyNumber)台")
        }
    }
    
    func sellIBMComputer(_ number:Int) {
        if stock!.getStockNumber()<number {
            purchase?.buyIBMcomputer(number: number)
        }
        print("销售IBM电脑\(number)台")
        stock?.decrease(number)
    }

    func offSale() {
        print("折价销售IBM电脑\(stock!.getStockNumber())台")
    }

    func clearStock() {
        sale?.offSale()
        purchase?.refuseBuyIBM()
    }
    
    func main() {
        purchase?.buyIBMcomputer(number: 100)
        sale?.sellIBMComputer(1)
        stock?.clearStock()
    }

}
