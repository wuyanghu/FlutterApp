//
//  GamePlayer.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/20.
//

import Foundation

protocol IGamePlayer {
    func login(_ user:String,_ password:String)
    func killBoss()
    func upgrade()
}

class GamePlayerProxy: IGamePlayer {
    
    var gamePlayer:GamePlayer?

    init(_ gamePlayer:GamePlayer) {
        self.gamePlayer = gamePlayer
    }
    
    func login(_ user:String,_ password:String) {
        gamePlayer?.login(user, password)
    }
    
    func killBoss() {
        gamePlayer?.killBoss()
    }
    
    func upgrade() {
        gamePlayer?.upgrade()
    }
}

class GamePlayer: IGamePlayer {
    
    var name:String
    
    init(_ name:String) {
        self.name = name
    }
    
    func login(_ user: String, _ password: String) {
        print("登录名为\(user)的用户\(name)登录成功")
    }
    
    func killBoss() {
        print("\(name)在打怪")
    }
    
    func upgrade() {
        print("\(name)又升了一级！")
    }
    
}

public class DelegateMain:NSObject {
    @objc public func main() {
        let proxy = GamePlayerProxy.init(GamePlayer.init("张三"))
        
        proxy.login("zhangsan", "password")
        proxy.killBoss()
        proxy.upgrade()
    }
}
