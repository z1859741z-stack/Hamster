//
//  DoubaoStyle.swift
//
//  「豆包风格」外观的取色与尺寸常量。
//  只仿外观与布局：所有数值由豆包输入法 iOS 版截图用 PIL 取色/量得（见各处注释），
//  不含豆包任何代码或素材；图标一律用 SF Symbols 或代码绘制。
//
//  参考（全部是 iOS 版）：浅色取色用 App Store 截图（as1 / as6，1284px 宽官方图）；
//  几何用真机截图 ref3（深色，430pt 宽设备）和 appinn 深色截图（390pt 宽，3x），两者按屏宽比例一致；
//  旧的 ref4 / ref2 是安卓版（底部 ∨ + 地球是安卓导航栏），只作辅助。
//  键盘底色不自己画：沿用近乎透明的背景，让系统键盘底色透上来
//  （实测浅色 225,226,230 与豆包截图的 225,226,230 一致，且不会和系统地球键那条出现分界）。
//

import UIKit

enum DoubaoStyle {
  // MARK: - 按键底色

  /// 字母键 / 空格 / ，。键 / 中英键：浅色纯白（ref4 取色 255,255,255）。
  static let lightKey = UIColor.white
  /// 字母键按下：浅色用功能键的灰（豆包上滑示意图里按下的键变灰）。
  static let lightKeyPressed = rgb(190, 193, 198)
  /// 功能键（⇧ ⌫ 123 换行）：浅色 iOS App Store 截图 as6 / as1 取色 190,193,198 = #BEC1C6（安卓 ref4 是 #C6C9D0）。
  static let lightFunctionKey = rgb(190, 193, 198)
  /// 功能键按下：浅色变白（与系统键盘一致）。
  static let lightFunctionKeyPressed = UIColor.white

  /// 字母键：深色 ref3 / appinn 真机取色 102,102,102 = #666666。
  static let darkKey = rgb(102, 102, 102)
  static let darkKeyPressed = rgb(61, 61, 61)
  /// 功能键：深色 ref3 61,61,61 / appinn 60,60,60 = #3D3D3D。
  static let darkFunctionKey = rgb(61, 61, 61)
  static let darkFunctionKeyPressed = rgb(102, 102, 102)

  /// 蓝色回车键（发送/搜索/前往/完成…）：iOS App Store 截图 as6 / as1 取色 71,126,255 = #477EFF。按下色为估值。
  static let returnBlue = rgb(71, 126, 255)
  static let returnBluePressed = rgb(52, 100, 214)

  // MARK: - 文字 / 图标

  /// 按键主文字：浅色纯黑（ref4 0,0,0），深色纯白。
  static func keyForeground(dark: Bool) -> UIColor { dark ? .white : .black }

  /// 中英键上的小「英」与弧形箭头：浅色 ref4 取色约 171,171,171。
  static func secondaryGlyph(dark: Bool) -> UIColor { dark ? rgb(170, 170, 170) : rgb(171, 171, 171) }

  /// ，。键上的小「。」：浅色 ref4 取色约 143,143,143。
  static func periodGlyph(dark: Bool) -> UIColor { dark ? rgb(185, 185, 185) : rgb(143, 143, 143) }

  /// 空格中间的声波图标：浅色 ref4 取色约 142,142,142。
  static func spaceWave(dark: Bool) -> UIColor { dark ? rgb(190, 190, 190) : rgb(142, 142, 142) }

  // MARK: - 阴影

  /// 按键底部细阴影：浅色 as6 在 226 的底色上压到约 160（≈ 黑 28%），约 1pt 硬边；
  /// 深色 appinn 43 → 34~39（≈ 黑 18%），约 1pt。
  static func keyShadow(dark: Bool) -> UIColor { dark ? UIColor.black.withAlphaComponent(0.18) : UIColor.black.withAlphaComponent(0.28) }
  static let keyShadowOffset: CGFloat = 1

  // MARK: - 工具栏（未输入时）

  /// 圆形按钮 / 「点击说话」胶囊底色：浅色 as1 取色 249,249,251 = #F9F9FB；
  /// 深色按 iOS 深色工具栏面板截图（x31）圆钮 75,75,75 = #4B4B4B。
  static func toolbarButtonBackground(dark: Bool) -> UIColor { dark ? rgb(75, 75, 75) : rgb(249, 249, 251) }
  static func toolbarButtonPressedBackground(dark: Bool) -> UIColor { dark ? rgb(61, 61, 61) : lightKeyPressed }
  /// 工具栏图标与「点击说话」文字：浅色 as1 取色 119,119,120；深色估值。
  static func toolbarForeground(dark: Bool) -> UIColor { dark ? rgb(205, 205, 205) : rgb(119, 119, 120) }

  // MARK: - 候选栏

  /// 候选字约 20pt 黑色；输入拼音时首选：白色圆角底 + 蓝字、字号不放大（输入中截图 c20）。
  static let candidateFontSize: CGFloat = 20
  static let preferredCandidateFontSize: CGFloat = 20
  static func candidateText(dark: Bool) -> UIColor { dark ? .white : .black }
  static func preferredCandidateText(dark: Bool) -> UIColor { dark ? rgb(120, 160, 255) : returnBlue }
  static func preferredCandidateBackground(dark: Bool) -> UIColor { dark ? darkKey : .white }

  // MARK: - 回车键（输入框为空时变灰，App Store as3 取色）

  /// 输入框为空：底色同功能键（as3 189,194,200 ≈ 功能键 #BEC1C6），文字灰（as3 字最深处约 123,126,131，取 125,128,133）；深色为估值。
  static func disabledReturnBackground(dark: Bool) -> UIColor { dark ? darkFunctionKey : lightFunctionKey }
  static func disabledReturnText(dark: Bool) -> UIColor { dark ? rgb(140, 140, 140) : rgb(125, 128, 133) }

  static func phoneticText(dark: Bool) -> UIColor { dark ? rgb(190, 190, 190) : rgb(110, 110, 110) }

  // MARK: - 按下气泡（无尖角的圆角矩形浮在按键正上方；豆包设置页「上滑输入」示意图量得）

  /// 气泡宽 ≈ 键宽 × 1.45，高 ≈ 键高 × 1.25，底边距按键顶约 1.5pt，圆角约为气泡宽的 0.16。
  static let calloutWidthScale: CGFloat = 1.45
  static let calloutHeightScale: CGFloat = 1.25
  static let calloutGap: CGFloat = 1.5

  // MARK: - 辅助

  static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
    UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1)
  }
}

/// 豆包风格几何（全部按竖屏屏宽等比换算；ref3 真机 430pt 宽与 appinn 390pt 宽两张截图比例一致）。
enum DoubaoMetrics {
  /// 行距 / 屏宽：ref3 137/1000、appinn 164/1170 → 取 0.1385（440pt ≈ 61pt）。
  static let rowHeightRatio: CGFloat = 0.1385
  /// 键高 / 屏宽：ref3 113/1000、appinn 133/1170 → 0.1135（440pt ≈ 50pt）。
  static let keyHeightRatio: CGFloat = 0.1135
  /// 键间横向空隙 / 屏宽：ref3 14/1000（440pt ≈ 6.2pt）；最外侧按键距屏边 = 半个空隙（ref3 7/1000）。
  static let horizontalGapRatio: CGFloat = 0.014
  /// 圆角 / 屏宽：ref3 圆角约 18~20px/1000（440pt ≈ 8.5pt）。
  static let cornerRadiusRatio: CGFloat = 0.0193
  /// 键盘顶 → 第一排键顶 / 屏宽：ref3（语音条占位）164/1000、App Store as1 180px/1114px×0.1 节距一致 → 0.164。
  static let toolbarToFirstKeyTop: CGFloat = 0.164

  static func rowHeight(width: CGFloat) -> CGFloat { (width * rowHeightRatio * 2).rounded() / 2 }
  static func verticalInset(width: CGFloat) -> CGFloat { ((width * (rowHeightRatio - keyHeightRatio)) / 2 * 4).rounded() / 4 }
  /// 按键横向内边距：r2 按 ref3 键宽/节距 0.85 对照模拟器同口径实测，440pt 取 3.5pt（≈ 0.008W，按 0.25pt 取整）。
  /// 只缩小按键的可见底板，KeyboardButton 本身仍铺满整个节距，触控热区覆盖键缝。
  static let horizontalInsetRatio: CGFloat = 3.5 / 440
  static func horizontalInset(width: CGFloat) -> CGFloat { ((width * horizontalInsetRatio) * 4).rounded() / 4 }
  static func cornerRadius(width: CGFloat) -> CGFloat { ((width * cornerRadiusRatio) * 2).rounded() / 2 }

  // 工具栏（App Store as1：以按键节距 0.1W 为尺）
  /// 圆钮直径 = 胶囊高 ≈ 0.0867W（440pt ≈ 38pt）。
  static func toolbarButtonDiameter(width: CGFloat) -> CGFloat { (width * 0.0867).rounded() }
  /// 胶囊宽 ≈ 0.285W（440pt ≈ 125pt；r2 对照 App Store as1 重量）。
  static func toolbarPillWidth(width: CGFloat) -> CGFloat { (width * 0.285).rounded() }
  /// 圆钮左边距 = 按键横向内边距 + 0.0236W（即 Q 键左缘再往右 0.0236W；440pt ≈ 13.9pt）。
  static func toolbarSideMargin(width: CGFloat) -> CGFloat { ((horizontalInset(width: width) + width * 0.0236) * 2).rounded() / 2 }
  /// 圆钮与胶囊间距 ≈ 0.030W（440pt ≈ 13pt）。
  static func toolbarSpacing(width: CGFloat) -> CGFloat { (width * 0.030).rounded() }
  /// 工具栏按钮整体相对工具栏中线下移：r1 为 -0.5（圆钮中心比 as1 高 1.6pt），r2 下移 2pt 后反而低 1.0~1.4pt，取 +0.5。
  static let toolbarButtonDownShift: CGFloat = 0.5
}
