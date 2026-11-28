//
//  UIComponentsDemoView.swift
//  SwiftStudy
//
//  SwiftUI 常用 UI 速查：输入控件 / 展示类 / 布局 / 容器与分组。
//  每一项都能直接点、直接拖，改 @State 就能看到界面怎么跟着变。
//

import SwiftUI

// MARK: - 目录
struct UIComponentsDemoView: View {
    var body: some View {
        List {
            NavigationLink("输入控件：TextField / Toggle / Slider / Stepper / Picker") {
                InputControlsDemo()
            }
            NavigationLink("展示类：Text / Label / Image / ProgressView / 形状") {
                DisplayDemo()
            }
            NavigationLink("布局：HStack / ZStack / LazyVGrid / Grid") {
                LayoutDemo()
            }
            NavigationLink("容器与分组：Group / Section / GroupBox / DisclosureGroup") {
                ContainerDemo()
            }
        }
        .navigationTitle("SwiftUI 常用 UI")
    }
}

// MARK: - 1. 输入控件（Form 是最省事的载体）
struct InputControlsDemo: View {
    @State private var nickname = ""
    @State private var password = ""
    @State private var bio = ""
    @State private var pushEnabled = true
    @State private var volume: Double = 0.5
    @State private var count = 1
    @State private var flavor = "香草"
    @State private var birthday = Date()
    @State private var tint: Color = .blue

    var body: some View {
        Form {
            Section("文本") {
                TextField("昵称", text: $nickname)
                    .textInputAutocapitalization(.never)
                SecureField("密码", text: $password)
                // TextEditor 没有占位符，多行输入只能用它
                TextEditor(text: $bio)
                    .frame(height: 72)
            }

            Section("开关与数值") {
                Toggle("推送通知", isOn: $pushEnabled)
                // Slider 只给连续值，需要整数就用 Stepper 或在 onChange 里取整
                Slider(value: $volume, in: 0...1) {
                    Text("音量")
                }
                Stepper("数量：\(count)", value: $count, in: 1...10)
            }

            Section("选择") {
                Picker("口味", selection: $flavor) {
                    ForEach(["香草", "巧克力", "抹茶"], id: \.self) { Text($0) }
                }
                DatePicker("生日", selection: $birthday, displayedComponents: .date)
                ColorPicker("主题色", selection: $tint)
            }

            Section("当前值") {
                Text("昵称：\(nickname.isEmpty ? "（空）" : nickname)")
                Text("音量：\(volume, specifier: "%.2f")")
                Text("口味：\(flavor)")
            }
        }
        .navigationTitle("输入控件")
    }
}

// MARK: - 2. 展示类（不接收输入的纯展示元素）
struct DisplayDemo: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Group {
                    Text("大标题").font(.largeTitle).bold()
                    Text("正文").font(.body)
                    Text("说明文字").font(.caption).foregroundStyle(.secondary)
                }

                Label("带图标的标签", systemImage: "star.fill")

                HStack(spacing: 16) {
                    Image(systemName: "swift")
                        .font(.system(size: 44))
                        .foregroundStyle(.orange)
                    Image(systemName: "iphone")
                        .font(.system(size: 44))
                        .foregroundStyle(.blue)
                }

                // 两种 ProgressView：不确定进度 / 确定进度
                HStack(spacing: 16) {
                    ProgressView()
                    ProgressView(value: 0.4)
                        .frame(width: 120)
                    Gauge(value: 0.6, in: 0...1) {
                        Text("内存")
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                }

                Divider()

                // 形状：填色用 fill，描边用 stroke
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 10).fill(.blue).frame(width: 56, height: 40)
                    Circle().fill(.green).frame(width: 40, height: 40)
                    Capsule().stroke(.orange, lineWidth: 2).frame(width: 64, height: 32)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("展示类")
    }
}

// MARK: - 3. 布局
struct LayoutDemo: View {
    private let colors: [Color] = [.red, .orange, .yellow, .green, .blue, .purple]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("HStack：横向排").font(.headline)
                HStack(spacing: 8) {
                    ForEach(0..<3) { index in
                        block(colors[index])
                    }
                }

                Text("ZStack：叠放，后写的在上面").font(.headline)
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.gray.opacity(0.15))
                        .frame(height: 72)
                    Text("我在最上层")
                }

                Text("LazyVGrid：按最小宽度自适应列数").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 8) {
                    ForEach(0..<6, id: \.self) { index in
                        block(colors[index])
                    }
                }

                Text("Grid：行内可跨列的二维网格（iOS 16+）").font(.headline)
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        block(.red)
                        block(.green)
                    }
                    GridRow {
                        block(.blue)
                            .gridCellColumns(2) // 这一格横跨两列
                    }
                }
            }
            .padding()
        }
        .navigationTitle("布局")
    }

    // 抽出来复用，省得每个格子写一遍 frame
    private func block(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(color)
            .frame(height: 40)
    }
}

// MARK: - 4. 容器与分组
struct ContainerDemo: View {
    @State private var advancedOn = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Group：透明，不参与布局").font(.headline)
                // 三行文字本身不会被分组，Group 只让修饰符一次生效
                Group {
                    Text("第一行")
                    Text("第二行")
                    Text("第三行")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                Text("GroupBox：自带卡片背景和标题").font(.headline)
                GroupBox("账户") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("用户名：demo")
                        Text("套餐：免费版")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("DisclosureGroup：可折叠").font(.headline)
                DisclosureGroup("高级设置", isExpanded: $advancedOn) {
                    Toggle("自动更新", isOn: .constant(true))
                    Toggle("后台刷新", isOn: .constant(false))
                }

                Text("Section：只有放进 List / Form 才有分组语义").font(.headline)
                // 放在普通 VStack 里，Section 退化成一个 Group；放进 List 才有分节和 header
                List {
                    Section("第一组") {
                        Text("A")
                        Text("B")
                    }
                    Section("第二组") {
                        Text("C")
                    }
                }
                .listStyle(.insetGrouped)
                .frame(height: 200)
                .scrollDisabled(true)
            }
            .padding()
        }
        .navigationTitle("容器与分组")
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        UIComponentsDemoView()
    }
}
