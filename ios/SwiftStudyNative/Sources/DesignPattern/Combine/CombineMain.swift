//
//  CombineMain.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/29.
//

import Foundation

public class CombineMain: NSObject {
    @objc public func main() {
        
        //首先产生了一个根节点
        let ceo = Branch("王大麻子","总经理",100000) //产生三个部门经理，也就是树枝节点
        let developDep = Branch("刘大瘸子","研发部门经理",10000)
        let salesDep = Branch("马二拐子","销售部门经理",20000)
        let financeDep = Branch("赵三驼子","财务部经理",30000) //再把三个小组长产生出来
        let firstDevGroup = Branch("杨三乜斜","开发一组组长",5000)
        let secondDevGroup = Branch("吴大棒槌","开发二组组长",6000); //剩下的就是我们这些小兵了,就是路人甲、路人乙
        let a = Leaf("a","开发人员",2000)
        let b = Leaf("b","开发人员",2000)
        let c = Leaf("c","开发人员",2000)
        let d = Leaf("d","开发人员",2000)
        let e = Leaf("e","开发人员",2000)
        let f = Leaf("f","开发人员",2000)
        let g = Leaf("g","开发人员",2000)
        let h = Leaf("h","销售人员",5000)
        let i = Leaf("i","销售人员",4000)
        let j = Leaf("j","财务人员",5000)
        let k = Leaf("k","CEO秘书",8000)
        let zhengLaoLiu = Leaf("郑老六","研发部副总",20000); //该产生的人都产生出来了，然后我们怎么组装这棵树 //首先是定义总经理下有三个部门经理
        ceo.add(developDep);
        ceo.add(salesDep);
        ceo.add(financeDep); //总经理下还有一个秘书
        ceo.add(k) //定义研发部门下的结构
        developDep.add(firstDevGroup);
        developDep.add(secondDevGroup); //研发部经理下还有一个副总
        developDep.add(zhengLaoLiu); //看看开发两个开发小组下有什么
        firstDevGroup.add(a);
        firstDevGroup.add(b);
        firstDevGroup.add(c);
        secondDevGroup.add(d);
        secondDevGroup.add(e);
        secondDevGroup.add(f); //再看销售部下的人员情况
        salesDep.add(h);
        salesDep.add(i); //最后一个财务
        financeDep.add(j); //打印写完的树状结构
        print(ceo.getInfo())//打印出来整个树形
        getAllSubordinateInfo(ceo.getSubordinateInfo());
        
    }
    //遍历所有的树枝节点，打印出信息 private static void
    func getAllSubordinateInfo(_ subordinateList:[CombineCrop]) {
        let length = subordinateList.count //定义一个ArrayList长度，不要在for循环中每次计算
        for m in 0..<length {
            let s = subordinateList[m]
            if s is Leaf {//是个叶子节点，也就是员工
                let employee:Leaf = s as! Leaf
                print(employee.getInfo())
            }else{
                let branch:Branch = s as! Branch
                print(branch.getInfo())
                getAllSubordinateInfo(branch.getSubordinateInfo())
            }
        }
    }
}

