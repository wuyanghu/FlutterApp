//
//  UIKitQuoteDemo.swift
//  SwiftStudy
//
//  把 UIKit 版的行情列表接进 SwiftUI 的导航栈。
//  这也是真实项目里最常见的混合方式：UIViewControllerRepresentable 包一层。
//

import SwiftUI

struct UIKitQuoteDemoView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> QuoteListViewController {
        QuoteListViewController()
    }

    func updateUIViewController(_ uiViewController: QuoteListViewController, context: Context) {
    }
}
