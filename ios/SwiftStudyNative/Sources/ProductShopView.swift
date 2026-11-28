//
//  ProductShopView.swift
//  SwiftStudy
//
//  SwiftUI 现代架构核心案例（iOS 17+ 语法）：
//  @Observable 状态管理 / @Binding 父子传值 / NavigationStack 路由 /
//  async-await 异步加载 / ViewModifier 组件化样式 / 响应式列表与交互
//

import SwiftUI

// MARK: - 1. 数据模型 (Model)
struct Product: Identifiable, Hashable {
    let id: UUID = UUID()
    let name: String
    let price: Double
    let category: String
    var isFavorite: Bool = false
}

// MARK: - 2. 状态管理 (ViewModel - 采用 iOS 17+ @Observable)
@Observable
final class ProductViewModel {
    var products: [Product] = []
    var isLoading: Bool = false
    var searchText: String = ""

    // 计算属性：过滤搜索结果
    var filteredProducts: [Product] {
        if searchText.isEmpty {
            return products
        } else {
            return products.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
    }

    // 异步模拟网络请求
    @MainActor
    func fetchProducts() async {
        isLoading = true
        defer { isLoading = false }

        // 模拟网络延迟
        try? await Task.sleep(for: .seconds(1))

        self.products = [
            Product(name: "MacBook Pro 16", price: 19999, category: "Mac"),
            Product(name: "iPhone 16 Pro", price: 7999, category: "iPhone"),
            Product(name: "iPad Air", price: 4799, category: "iPad"),
            Product(name: "AirPods Pro", price: 1899, category: "Audio")
        ]
    }

    func toggleFavorite(product: Product) {
        if let index = products.firstIndex(where: { $0.id == product.id }) {
            products[index].isFavorite.toggle()
        }
    }
}

// MARK: - 3. 自定义 ViewModifier (修饰器组合)
struct CardStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding()
            .background(Color(.secondarySystemGroupedBackground))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

extension View {
    func cardStyle() -> some View {
        self.modifier(CardStyleModifier())
    }
}

// MARK: - 4. 主视图 (Main View)
struct ProductListView: View {
    // 初始化 ViewModel 状态
    @State private var viewModel = ProductViewModel()
    @State private var path = NavigationPath() // 编程式路由栈
    // 预算只是这一页的筛选条件，不是商品数据的一部分，所以留在视图本地
    @State private var budget: Double = 20000

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 8) {
                BudgetSelector(budget: $budget, range: 1000...20000)

                if viewModel.isLoading {
                    Spacer()
                    ProgressView("加载数据中...")
                    Spacer()
                } else if visibleProducts.isEmpty {
                    ContentUnavailableView(
                        "没有符合预算的产品",
                        systemImage: "magnifyingglass",
                        description: Text("调高预算上限，或换个关键词")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(visibleProducts) { product in
                            // 路由卡片：点击进入详情
                            NavigationLink(value: product) {
                                ProductRowCard(product: product) {
                                    viewModel.toggleFavorite(product: product)
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                    .listStyle(.plain)
                    .refreshable {
                        await viewModel.fetchProducts()
                    }
                }
            }
            .navigationTitle("Apple 商店")
            .searchable(text: $viewModel.searchText, prompt: "搜索产品")
            // 响应式强类型路由解包
            .navigationDestination(for: Product.self) { product in
                ProductDetailView(product: product)
            }
            // 视图加载时触发异步 Task
            .task {
                if viewModel.products.isEmpty {
                    await viewModel.fetchProducts()
                }
            }
        }
    }

    /// 搜索词由 ViewModel 管，预算由本页管，两者在这里汇合
    private var visibleProducts: [Product] {
        viewModel.filteredProducts.filter { $0.price <= budget }
    }
}

// MARK: - 5. 预算筛选器 (@Binding 场景：子视图拿到父视图状态的写入权)
struct BudgetSelector: View {
    // 不持有 budget，只拿到「写回父视图」的能力；Slider 拖动时改的是 ProductListView 的 @State
    @Binding var budget: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("预算上限")
                Spacer()
                Text("¥\(Int(budget))")
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundColor(.secondary)

            Slider(value: $budget, in: range, step: 1000)
        }
        .padding(.horizontal)
    }
}

// MARK: - 6. 列表 Cell 子视图 (Component View)
struct ProductRowCard: View {
    let product: Product
    let onFavoriteToggle: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(product.name)
                    .font(.headline)
                Text("¥\(product.price, specifier: "%.2f")")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // 收藏按钮 (防止触发 NavigationLink 点击事件)
            Button(action: onFavoriteToggle) {
                Image(systemName: product.isFavorite ? "heart.fill" : "heart")
                    .foregroundColor(product.isFavorite ? .red : .gray)
            }
            .buttonStyle(.plain)
        }
        .cardStyle() // 使用自定义的 ViewModifier
    }
}

// MARK: - 7. 详情页视图 (Detail View)
struct ProductDetailView: View {
    let product: Product

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "laptopcomputer")
                .resizable()
                .scaledToFit()
                .frame(height: 120)
                .foregroundColor(.accentColor)
                .padding()

            Text(product.name)
                .font(.largeTitle)
                .bold()

            Text("分类：\(product.category)")
                .font(.callout)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(8)

            Text("¥\(product.price, specifier: "%.2f")")
                .font(.title)
                .foregroundColor(.red)

            Spacer()

            Button(action: {}) {
                Text("立即购买")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(10)
            }
        }
        .padding()
        .navigationTitle("商品详情")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Preview
#Preview {
    ProductListView()
}
