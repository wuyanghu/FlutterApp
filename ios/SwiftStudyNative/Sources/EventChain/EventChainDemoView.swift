//
//  EventChainDemoView.swift
//  SwiftStudyNative
//
//  把 UIKit 版的事件链实验台接进 SwiftUI 导航栈，
//  与行情列表 UIKit 版相同的混合方式：UIViewControllerRepresentable 包一层。
//

import SwiftUI

struct EventChainDemoView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> EventChainDemoViewController {
        EventChainDemoViewController()
    }

    func updateUIViewController(_ uiViewController: EventChainDemoViewController, context: Context) {
    }
}