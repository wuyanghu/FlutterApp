//
//  QuoteCell.swift
//  SwiftStudy
//
//  UIKit 版的行情行。刻意保留和 SwiftUI 版同样的写法问题：
// 每次 configure 都新建 NumberFormatter / DateFormatter（DateFormatter 尤其贵）。
//

import UIKit

final class QuoteCell: UITableViewCell {
    static let reuseID = "QuoteCell"

    private let symbolLabel = UILabel()
    private let timeLabel = UILabel()
    private let priceLabel = UILabel()
    private let percentLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        setupSubviews()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupSubviews() {
        symbolLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        timeLabel.textColor = .secondaryLabel
        priceLabel.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        percentLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        let left = UIStackView(arrangedSubviews: [symbolLabel, timeLabel])
        left.axis = .vertical
        left.spacing = 3
        left.alignment = .leading

        let right = UIStackView(arrangedSubviews: [priceLabel, percentLabel])
        right.axis = .vertical
        right.spacing = 3
        right.alignment = .trailing

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [left, spacer, right])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20)
        ])
    }

    func configure(with quote: Quote) {
        // 未优化点：这两个 formatter 在每次配置时都会重新构造
        let priceFormatter = NumberFormatter()
        priceFormatter.numberStyle = .decimal
        priceFormatter.minimumFractionDigits = 2
        priceFormatter.maximumFractionDigits = 2

        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss.SSS"

        symbolLabel.text = quote.symbol
        timeLabel.text = timeFormatter.string(from: quote.updatedAt)
        priceLabel.text = priceFormatter.string(from: NSNumber(value: quote.price)) ?? "—"
        percentLabel.text = (quote.changePercent >= 0 ? "+" : "") + String(format: "%.2f%%", quote.changePercent)

        let tint: UIColor
        switch quote.direction {
        case 1: tint = UIColor(red: 0.86, green: 0.24, blue: 0.24, alpha: 1)     // 涨红
        case -1: tint = UIColor(red: 0.11, green: 0.66, blue: 0.42, alpha: 1)    // 跌绿
        default: tint = .label
        }

        priceLabel.textColor = tint
        percentLabel.textColor = tint
        contentView.backgroundColor = quote.direction == 0 ? .clear : tint.withAlphaComponent(0.10)
    }
}
