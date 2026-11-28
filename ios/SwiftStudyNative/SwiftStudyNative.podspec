Pod::Spec.new do |s|
  s.name             = 'SwiftStudyNative'
  s.version          = '0.1.0'
  s.summary          = 'SwiftStudy 的界面与面试题代码，作为本地 pod 编进 Runner。'
  s.description      = <<-DESC
原 SwiftStudy 独立 App 去掉 App 壳（AppDelegate / SceneDelegate / Main.storyboard）
后整体搬进来：SwiftUI 界面、UIKit 混编（行情列表）、面试题代码。

用本地 pod 而不是把 33 个文件逐个加进 Runner 的 pbxproj：
源文件增删只要改目录，工程文件不用动。
                       DESC
  s.homepage         = 'https://github.com/wuyanghu/FlutterApp'
  s.license          = { :type => 'MIT' }
  s.author           = { 'wupeng' => 'wupeng@example.com' }
  s.source           = { :path => '.' }

  # MenuView 用了 NavigationStack(iOS 16) 和 @Observable(iOS 17)，
  # 所以这个 pod 和 Runner 的 deployment target 都必须是 17.0。
  s.ios.deployment_target = '17.0'
  s.swift_version    = '5.0'

  s.source_files     = 'Sources/**/*.{swift,h,m}'
  s.frameworks       = 'SwiftUI', 'UIKit', 'CoreBluetooth'

  # UDP Demo 的另一份实现用 GCDAsyncUdpSocket，对比裸 BSD socket 的写法。
  s.dependency 'CocoaAsyncSocket', '~> 7.6'
end
