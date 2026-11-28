//
//  Expression.swift
//  SwiftStudy
//
//  解释器模式：把一条表达式拆成终结符（变量）与非终结符（运算符）两类节点。
//

import Foundation

protocol Expression {
    func interpret(_ vars: [String: Int]) -> Int
}

class VarExpression: Expression {
    private let key: String

    init(_ key: String) {
        self.key = key
    }

    func interpret(_ vars: [String: Int]) -> Int {
        return vars[key] ?? 0
    }
}

class SymbolExpression: Expression {
    let left: Expression
    let right: Expression

    init(left: Expression, right: Expression) {
        self.left = left
        self.right = right
    }

    func interpret(_ vars: [String: Int]) -> Int {
        return 0//由子类实现
    }
}

class AddExpression: SymbolExpression {
    override func interpret(_ vars: [String: Int]) -> Int {
        return left.interpret(vars) + right.interpret(vars)
    }
}

class SubExpression: SymbolExpression {
    override func interpret(_ vars: [String: Int]) -> Int {
        return left.interpret(vars) - right.interpret(vars)
    }
}
