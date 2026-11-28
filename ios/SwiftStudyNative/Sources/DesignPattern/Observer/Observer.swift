//
//  Observer.swift
//  DesignPattern
//
//  Created by wupeng on 2020/3/11.
//

import Foundation

class Lisi: NSObject,Observer {
    func update(_ context: String) {
        print("李斯:观察到韩非子活动，开始向老板回报了")
        self.reportToQiShiHuang(context)
        print("李斯:汇报完毕")
    }

    func reportToQiShiHuang(_ reportContext:String) {
        print("李斯:报告，秦老板！韩非子有活动了--->\(reportContext)")
    }
}

class LiuSi: NSObject,Observer {
    func update(_ context: String) {
        print("刘斯:观察到韩非子活动,自己也开始活动了...")
        self.happy(context)
        print("刘斯:乐死了")
    }

    func happy(_ reportContext:String) {
        print("刘斯:因为\(reportContext),所以我快乐啊!")
    }
}

class WangSi: NSObject,Observer {
    func update(_ context: String) {
        print("王斯:观察到韩非子活动,自己也开始活动了...")
        self.cry(context)
        print("王斯:哭死了")
    }

    func cry(_ reportContext:String) {
        print("王斯:因为\(reportContext),所以我悲伤啊!")
    }
}
