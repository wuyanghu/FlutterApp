//
//  BridgeMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation
/*
 产品有:衣服、ipod、房子
 生产产品公司有:服装厂、电子厂、房地产商
 现在要求是:服装厂能生产各种产品，电子厂能生产各种产品，房地产商能生产各种产品
 
 绘制:
 绘制矩形、圆形、椭圆、正方形
 不同的颜色，如红色、绿色、蓝色
 要求:各种图形需要不同的颜色
 */

public class BridgeMain:NSObject {
    @objc public func main() {
        let ipodProduct = IPodProduct()
        let houseProduct = HouseProduct()
        let clothesProduct = ClothesProduct()
        
        let house = HouseCorp.init(houseProduct)
        let ipod = IPodCorp.init(ipodProduct)
        let clothes = ClothesCorp.init(clothesProduct)
        
        house.makeMoney()
        ipod.makeMoney()
        clothes.makeMoney()
    }
    
    @objc public func main2() {
        let red = Red()
        let green = Green()
        let blue = Blue()
        
        var graphings:[BaseGraphing] = [BaseGraphing]()
        
        let redSquare = BridgeSquare.init(color: red)
        let greenSquare = BridgeSquare.init(color: green)
        let blueSquare = BridgeSquare.init(color: blue)
        
        graphings.append(redSquare)
        graphings.append(greenSquare)
        graphings.append(blueSquare)
        
        let redCircle = BridgeCircle.init(color: red)
        let greenCircle = BridgeCircle.init(color: green)
        let blueCircle = BridgeCircle.init(color: blue)
        
        graphings.append(redCircle)
        graphings.append(greenCircle)
        graphings.append(blueCircle)
        
        let redRectangle = BridgeRectangle.init(color: red)
        let greenRectangle = BridgeRectangle.init(color: green)
        let blueRectangle = BridgeRectangle.init(color: blue)
        
        graphings.append(redRectangle)
        graphings.append(greenRectangle)
        graphings.append(blueRectangle)
        
        let redElipse = BridgeElipse.init(color: red)
        let greenElipse = BridgeElipse.init(color: green)
        let blueElipse = BridgeElipse.init(color: blue)
        
        graphings.append(redElipse)
        graphings.append(greenElipse)
        graphings.append(blueElipse)
        
        for graphing in graphings {
            graphing.drawShape()
        }
    }
}
