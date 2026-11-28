//
//  VisitorMan.swift
//  DesignPatternDemo
//
//  Created by wupeng on 2020/3/4.
//  Copyright © 2020 wupeng. All rights reserved.
//

import Foundation

public class VisitorMain: NSObject {
    @objc public func main() {
        var graphings:[Employee] = [Employee]()
        
        let zhangSan = CommonEmployee.init( "张三",  1800, "男", "编写Java程序，绝对的蓝领、苦工加搬运工")
        graphings.append(zhangSan)
        
        let liSi = CommonEmployee.init( "李四", 1900, "女", "页面美工，审美素质太不流行了!")
        graphings.append(liSi)

        let wangWu = Manager.init( "王五", 18750, "女", "基本上是负值,但是我会拍马屁呀")
        graphings.append(wangWu)

        for emp in graphings {
            emp.accept(visitor: Visitor())
        }
    }
}
