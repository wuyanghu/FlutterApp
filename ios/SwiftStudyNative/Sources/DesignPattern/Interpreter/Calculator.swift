//
//  Calculator.swift
//  SwiftStudy
//
//  解释器模式的组装：把 "a+b-c" 这样的表达式串按运算符切分，边扫边建表达式树。
//

import Foundation

class Calculator {
    func build(_ expStr: String) -> Expression? {
        var stack: [Expression] = []
        let chars = Array(expStr)
        var index = 0

        while index < chars.count {
            let symbol = chars[index]
            switch symbol {
            case "+", "-":
                //运算符左边是已经入栈的表达式，右边一定是变量
                guard let left = stack.popLast(), index + 1 < chars.count else {
                    return nil
                }
                index += 1
                let right = VarExpression(String(chars[index]))
                if symbol == "+" {
                    stack.append(AddExpression(left: left, right: right))
                } else {
                    stack.append(SubExpression(left: left, right: right))
                }
            default:
                stack.append(VarExpression(String(symbol)))
            }
            index += 1
        }

        return stack.last
    }
}
