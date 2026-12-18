import SwiftUI

// MARK: - 光纹琉璃（Optic Pebble）纯原生 GPU 渲染组件集
// 零第三方依赖、零图片资源、120fps 矢量绘制、极低内存占用

/// 1. 冰蓝棱纹内发光深渊玻璃（单视觉焦点专用：中心纯黑深邃 + 内沿冰蓝光晕 + 竖向光学棱纹）
struct OpticFlutedGlassSurface: View {
    var cornerRadius: CGFloat = 32
    var tint: Color = Color(red: 0.48, green: 0.72, blue: 1.0)
    var ridgePitch: CGFloat = 5.2
    var ridgeOpacity: Double = 0.88

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            // 深渊纯黑底层
            Color(red: 0.024, green: 0.036, blue: 0.062)

            // 内沿宽幅柔和冰蓝光晕（严格裁剪在形状内部，中心保持纯黑深邃）
            shape
                .strokeBorder(tint.opacity(0.68), lineWidth: 16)
                .blur(radius: 14)

            shape
                .strokeBorder(Color.white.opacity(0.36), lineWidth: 4.5)
                .blur(radius: 5)

            // 竖向长短错落光学棱纹（纯 Canvas 硬件绘制）
            Canvas { context, size in
                let w = size.width
                let h = size.height
                guard w > 4, h > 4 else { return }
                let pitch = max(3.6, ridgePitch)
                let barW: CGFloat = 1.8
                let cols = Int(w / pitch)

                for i in 0...cols {
                    let x = CGFloat(i) * pitch + 1.5
                    let nx = Double((x / w) * 2.0 - 1.0)
                    let absNx = abs(nx)
                    let edgeBoost = pow(absNx, 1.65)
                    let rTop = Self.hash(Double(i) * 1.41 + 2.3)
                    let rBot = Self.hash(Double(i) * 2.13 + 8.9)

                    // 左右弧壁处的贯穿细棱纹
                    if absNx > 0.70 {
                        let sideAlpha = (0.12 + edgeBoost * 0.24) * ridgeOpacity
                        context.fill(
                            Path(CGRect(x: x, y: 0, width: barW, height: h)),
                            with: .color(tint.opacity(sideAlpha))
                        )
                    }

                    // 顶部垂落光学竖纹
                    let topLen = h * CGFloat(0.17 + rTop * 0.27 + edgeBoost * 0.20)
                    let aTop = min(0.70, (0.20 + rTop * 0.24 + edgeBoost * 0.26) * ridgeOpacity)
                    let topRect = CGRect(x: x, y: 0, width: barW, height: topLen)
                    context.fill(
                        Path(topRect),
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(aTop * 0.82), location: 0.0),
                                .init(color: tint.opacity(aTop), location: 0.32),
                                .init(color: tint.opacity(0.0), location: 1.0)
                            ]),
                            startPoint: CGPoint(x: x, y: 0),
                            endPoint: CGPoint(x: x, y: topLen)
                        )
                    )

                    // 底部升起光学竖纹
                    let botLen = h * CGFloat(0.16 + rBot * 0.25 + edgeBoost * 0.20)
                    let aBot = min(0.68, (0.18 + rBot * 0.24 + edgeBoost * 0.26) * ridgeOpacity)
                    let botRect = CGRect(x: x, y: h - botLen, width: barW, height: botLen)
                    context.fill(
                        Path(botRect),
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: Color.white.opacity(aBot * 0.76), location: 0.0),
                                .init(color: tint.opacity(aBot), location: 0.32),
                                .init(color: tint.opacity(0.0), location: 1.0)
                            ]),
                            startPoint: CGPoint(x: x, y: h),
                            endPoint: CGPoint(x: x, y: h - botLen)
                        )
                    )
                }
            }
            .blendMode(.screen)

            // 中心深邃暗核遮罩，确保前景数字与文字极高对比度
            RadialGradient(
                colors: [
                    Color(red: 0.018, green: 0.028, blue: 0.050).opacity(0.88),
                    Color(red: 0.020, green: 0.032, blue: 0.056).opacity(0.55),
                    Color.clear
                ],
                center: .center,
                startRadius: 4,
                endRadius: 96
            )

            // 极细晶边（随当前光纹主色调柔和呼应）
            shape
                .strokeBorder(tint.opacity(0.42), lineWidth: 1)
        }
        .clipShape(shape)
    }

    private static func hash(_ n: Double) -> Double {
        let x = sin(n * 127.1 + 311.7) * 43758.5453123
        return x - floor(x)
    }
}

/// 2. 清透雾面玻璃托盘（主界面分组容器 / 多按钮小组件容器）
struct OpticSmokyTrayBackground: View {
    var cornerRadius: CGFloat = 24
    var isDark: Bool = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(isDark ? Color.white.opacity(0.068) : Color.white.opacity(0.62))
            shape
                .strokeBorder(isDark ? Color.white.opacity(0.18) : Color.white.opacity(0.85), lineWidth: 4)
                .blur(radius: 6)
                .opacity(0.45)
            shape
                .strokeBorder(isDark ? Color.white.opacity(0.15) : Color.black.opacity(0.07), lineWidth: 0.85)
        }
        .clipShape(shape)
    }
}

/// 3. 左亮右雾折射胶囊背景（导航栏 / 滑块 / 拖放提示条）
struct OpticRefractivePillBackground: View {
    var isDark: Bool = true

    var body: some View {
        ZStack {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [
                                Color(red: 0.86, green: 0.93, blue: 1.0).opacity(0.30),
                                Color(red: 0.56, green: 0.67, blue: 0.80).opacity(0.20),
                                Color(red: 0.20, green: 0.25, blue: 0.32).opacity(0.42)
                            ]
                            : [
                                Color.white.opacity(0.88),
                                Color(red: 0.91, green: 0.94, blue: 0.98).opacity(0.76),
                                Color(red: 0.84, green: 0.88, blue: 0.94).opacity(0.68)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Capsule()
                .strokeBorder(
                    isDark ? Color.white.opacity(0.24) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.15),
                    lineWidth: 0.9
                )
        }
    }
}

/// 4. 独立鹅卵石四角微点锚标（仅用于独立大/中鹅卵石卡，不用于紧凑按钮）
struct OpticCornerDotsOverlay: View {
    var color: Color = Color.white.opacity(0.60)
    var inset: CGFloat = 12
    var dotSize: CGFloat = 2.6

    var body: some View {
        VStack {
            HStack {
                Circle().fill(color).frame(width: dotSize, height: dotSize)
                Spacer()
                Circle().fill(color).frame(width: dotSize, height: dotSize)
            }
            Spacer()
            HStack {
                Circle().fill(color).frame(width: dotSize, height: dotSize)
                Spacer()
                Circle().fill(color).frame(width: dotSize, height: dotSize)
            }
        }
        .padding(inset)
        .allowsHitTesting(false)
    }
}

/// 5. 高清圆点 LED 矩阵数字/短英文视图（纯 Canvas 绘制，Retina 零锯齿）
struct OpticDotMatrixText: View {
    let text: String
    var dotPitch: CGFloat = 2.4
    var color: Color = .white
    @Environment(\.colorScheme) private var colorScheme

    private static let glyphs: [Character: [String]] = [
        "0": ["01110","10001","10011","10101","11001","10001","01110"],
        "1": ["00100","01100","00100","00100","00100","00100","01110"],
        "2": ["01110","10001","00001","00110","01000","10000","11111"],
        "3": ["11110","00001","00001","01110","00001","00001","11110"],
        "4": ["00010","00110","01010","10010","11111","00010","00010"],
        "5": ["11111","10000","11110","00001","00001","10001","01110"],
        "6": ["01110","10000","11110","10001","10001","10001","01110"],
        "7": ["11111","00001","00010","00100","01000","01000","01000"],
        "8": ["01110","10001","10001","01110","10001","10001","01110"],
        "9": ["01110","10001","10001","01111","00001","00001","01110"],
        ".": ["000","000","000","000","000","010","010"],
        ":": ["000","010","010","000","010","010","000"],
        "-": ["000","000","000","111","000","000","000"],
        "+": ["000","010","010","111","010","010","000"],
        "/": ["0001","0001","0010","0010","0100","1000","1000"],
        "%": ["11001","11010","00100","00100","01011","10011","00000"],
        "°": ["010","101","010","000","000","000","000"],
        " ": ["00","00","00","00","00","00","00"],
        "B": ["11110","10001","10001","11110","10001","10001","11110"],
        "G": ["01110","10001","10000","10111","10001","10001","01110"],
        "K": ["10001","10010","10100","11000","10100","10010","10001"],
        "M": ["10001","11011","10101","10101","10001","10001","10001"],
        "T": ["11111","00100","00100","00100","00100","00100","00100"],
    ]

    private var computedWidth: CGFloat {
        var cols: CGFloat = 0
        for (idx, ch) in text.uppercased().enumerated() {
            let g = Self.glyphs[ch] ?? Self.glyphs[" "]!
            cols += CGFloat(g[0].count)
            if idx < text.count - 1 { cols += 1.1 }
        }
        return max(dotPitch, cols * dotPitch)
    }

    var body: some View {
        let w = computedWidth
        let h = 7.0 * dotPitch
        let resolvedColor: Color = (color == .primary)
            ? (colorScheme == .dark ? .white : Color(red: 0.08, green: 0.11, blue: 0.18))
            : color
        Canvas { context, _ in
            let r = dotPitch * 0.42
            var xCursor: CGFloat = 0
            for ch in text.uppercased() {
                let g = Self.glyphs[ch] ?? Self.glyphs[" "]!
                let cols = g[0].count
                for (rowIdx, rowStr) in g.enumerated() {
                    for (colIdx, bit) in rowStr.enumerated() where bit == "1" {
                        let cx = (xCursor + CGFloat(colIdx) + 0.5) * dotPitch
                        let cy = (CGFloat(rowIdx) + 0.5) * dotPitch
                        let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(resolvedColor))
                    }
                }
                xCursor += CGFloat(cols) + 1.1
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }
}
