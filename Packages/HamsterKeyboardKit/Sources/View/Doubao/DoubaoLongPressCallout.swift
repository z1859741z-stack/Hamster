//
//  DoubaoLongPressCallout.swift
//
//  豆包风格长按弹泡（伊森同机真机 IMG_1428「，。」键 / IMG_1429 字母 U）：
//  灰色弹泡主体浮在按键上方，用与按键同宽的「柄」连到按键底部，整体是一块；
//  选项横排，当前选中项是实心蓝色圆角块（白字）；按住左右滑动换选中，松手上屏选中项。
//  · 字母键：大写 | 小写（默认选中大写）。
//  · ，。键：换行 | 。| ，（默认选中「。」；英文键盘为 换行 | . | ,）。
//  几何见 DoubaoLayerMetrics（主体高 53.7pt、离按键顶 6pt、选项格高 41.5pt…）。
//

import UIKit

final class DoubaoLongPressCallout: UIView {
  struct Option {
    let title: String
    let isWide: Bool
  }

  let options: [Option]
  private(set) var selectedIndex: Int
  private let dark: Bool
  private let shape = CAShapeLayer()
  private let selection = UIView()
  private var labels: [UILabel] = []
  private var cellFrames: [CGRect] = []

  init(options: [Option], selectedIndex: Int, dark: Bool) {
    self.options = options
    self.selectedIndex = selectedIndex
    self.dark = dark
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    layer.addSublayer(shape)
    shape.fillColor = DoubaoLayerMetrics.calloutBackground(dark: dark).cgColor
    if !dark {
      shape.shadowColor = UIColor.black.cgColor
      shape.shadowOpacity = 0.18
      shape.shadowRadius = 3
      shape.shadowOffset = CGSize(width: 0, height: 1)
    }
    selection.backgroundColor = DoubaoStyle.returnBlue
    addSubview(selection)
    for option in options {
      let label = UILabel()
      label.text = option.title
      label.textAlignment = .center
      label.font = UIFont.systemFont(ofSize: option.isWide || option.title.count > 1 ? DoubaoLayerMetrics.calloutWordFontSize : DoubaoLayerMetrics.calloutLetterFontSize)
      addSubview(label)
      labels.append(label)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  /// 按按键可见框（在宿主视图坐标里）摆放；k = 屏宽/440，vs = 竖向缩放。
  func place(keyFrame: CGRect, cornerRadius: CGFloat, in container: CGRect, k: CGFloat, vs: CGFloat) {
    let padding = DoubaoLayerMetrics.calloutPadding * k
    let spacing = DoubaoLayerMetrics.calloutSpacing * k
    let isLetterCallout = options.allSatisfy { $0.title.count == 1 && ($0.title.first?.isLetter ?? false) }
    let single = isLetterCallout ? keyFrame.width : min(keyFrame.width, DoubaoLayerMetrics.calloutSymbolCellWidth * k)
    let widths = options.map { $0.isWide ? DoubaoLayerMetrics.calloutWideCellWidth * k : single }
    let bodyWidth = padding * 2 + widths.reduce(0, +) + spacing * CGFloat(max(0, widths.count - 1))
    let bodyHeight = DoubaoLayerMetrics.calloutBodyHeight * vs
    let bodyBottom = keyFrame.minY - DoubaoLayerMetrics.calloutBodyGap * vs
    // 默认选中格的中心对准按键中心（字母键再左移一个格间距，IMG_1429），再夹在键盘范围内。
    var offsetToSelected = padding
    for i in 0 ..< selectedIndex { offsetToSelected += widths[i] + spacing }
    offsetToSelected += widths[selectedIndex] / 2
    var bodyX = keyFrame.midX - offsetToSelected - (isLetterCallout ? DoubaoLayerMetrics.calloutLetterShift * k : 0)
    bodyX = min(max(bodyX, container.minX + 2), container.maxX - 2 - bodyWidth)
    let body = CGRect(x: bodyX, y: bodyBottom - bodyHeight, width: bodyWidth, height: bodyHeight)
    let total = body.union(keyFrame)
    frame = total

    let localBody = body.offsetBy(dx: -total.minX, dy: -total.minY)
    let localKey = keyFrame.offsetBy(dx: -total.minX, dy: -total.minY)
    let path = UIBezierPath(roundedRect: localBody, cornerRadius: cornerRadius)
    let stem = CGRect(x: localKey.minX, y: localBody.midY, width: localKey.width, height: localKey.maxY - localBody.midY)
    path.append(UIBezierPath(roundedRect: stem, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: cornerRadius, height: cornerRadius)))
    shape.path = path.cgPath
    shape.frame = bounds

    let cellHeight = DoubaoLayerMetrics.calloutCellHeight * vs
    var x = localBody.minX + padding
    cellFrames = widths.map { width in
      defer { x += width + spacing }
      return CGRect(x: x, y: localBody.midY - cellHeight / 2, width: width, height: cellHeight)
    }
    for (label, cell) in zip(labels, cellFrames) {
      label.frame = cell.offsetBy(dx: DoubaoLayerMetrics.inkCenteringOffset(for: label.text ?? "", size: label.font.pointSize), dy: 0)
    }
    selection.layer.cornerRadius = DoubaoLayerMetrics.calloutCellCornerRadius * k
    updateSelection()
  }

  /// 按住滑动：point 在本视图坐标里。
  func updateSelection(at point: CGPoint) {
    guard !cellFrames.isEmpty else { return }
    var best = selectedIndex, bestDistance = CGFloat.greatestFiniteMagnitude
    for (index, cell) in cellFrames.enumerated() {
      let distance = point.x < cell.minX ? cell.minX - point.x : (point.x > cell.maxX ? point.x - cell.maxX : 0)
      if distance < bestDistance { bestDistance = distance; best = index }
    }
    guard best != selectedIndex else { return }
    selectedIndex = best
    updateSelection()
  }

  private func updateSelection() {
    guard selectedIndex < cellFrames.count else { return }
    selection.frame = cellFrames[selectedIndex]
    for (index, label) in labels.enumerated() {
      label.textColor = index == selectedIndex ? .white : DoubaoStyle.keyForeground(dark: dark)
    }
  }
}
