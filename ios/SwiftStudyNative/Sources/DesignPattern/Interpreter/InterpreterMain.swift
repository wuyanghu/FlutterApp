//
//  InterpreterMain.swift
//  SwiftStudy
//
//  解释器模式入口。这个模式在实际业务里用得很少，主要价值是「语法规则可扩展」：
//  加一种运算符只要新增一个 SymbolExpression 子类，Calculator 里补一个 case。
//

import Foundation

public class InterpreterMain: NSObject {
    @objc public func main() {
        let expStr = "a+b-c"
        let vars = ["a": 100, "b": 20, "c": 40]

        guard let expression = Calculator().build(expStr) else {
            print("表达式解析失败")
            return
        }

        print("\(expStr) = \(expression.interpret(vars))，其中 a=100 b=20 c=40")
    }
}
