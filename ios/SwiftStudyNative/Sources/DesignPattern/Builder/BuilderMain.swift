//
//  BuilderMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/11/14.
//

import Foundation
/*
 1.按不同牌子组装各种类型的车子
 奔驰、宝马;启动、停止、喇叭、引擎
 
 2.组装各种品牌手机:https://blog.csdn.net/gdutxiaoxu/article/details/52124383
 手机品牌:索尼，三星，小米;分辨率，CPU，摄像
 */

public class BuilderMain:NSObject{
    @objc public func main(){
        let director = Director()
        
        director.getABMWModel()?.run()
        director.getBBMWModel()?.run()
        director.getCBenzModel()?.run()
        director.getDBenzModel()?.run()
    }
}
