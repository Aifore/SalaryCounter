import SwiftUI

/// 像素小猪的底稿：28 x 24 格，一个字符一格，想改样子直接改字符。
///
///     .  透明        K 描边          L 投币口
///     B  身体        D 暗面和网点    F 脚        E 耳朵内侧
///     S  鼻子        N 鼻孔          R 腮红      M 嘴
///     I  眼睛        W 高光          Y 金币      O 金币暗面
///
/// B D F E S R 会随进度从浅粉点亮成亮粉，其余颜色固定。
enum PixelPig {
    static let columns = 28
    static let rows = 24

    private static let art = [
        "............................",
        "............................",
        "............................",
        "...KKKK..............KKKK...",
        "..KBBBBKK..........KKBBBBK..",
        "..KBEEBBBK........KBBBEEBK..",
        "..KBEEEBBBKKKKKKKKBBBEEEBK..",
        "..KBEEBBBBBBBBBBBBBBBBEEBK..",
        "..KBEBBBBLLLLLLLLLLBBBBEBK..",
        "...KBBBBBBBBBBBBBBBBBBBDK...",
        "..KBBBIIBBBBBBBBBBBBIIBBDK..",
        "..KWBIWIIBBBBBBBBBBIWIIDBK..",
        ".KBWBIIIIBBKKKKKKBBIIIIBDBK.",
        ".KBBBBIIBBKSSSSSSKBBIIBDBDK.",
        ".KBBBBBBBBKSNSSNSKBBBBBBDDK.",
        ".KBRRRBBBBKSNSSNSKBBBBRRRDK.",
        ".KBBRRBBBBBKKKKKKBBBBBRRDDK.",
        ".KBBBBBBBBBBBBBBBBBBBDBDDDK.",
        "..KBBBBBBBBMBBBBMBBBDBDDDK..",
        "..KDBDBBBBBBMMMMBBBDBDDDDK..",
        "...KDBDBDBDBBBDBDBDDDDDDK...",
        "....KFFFBDBDBDBDDDDDFFFK....",
        "....KFFFKKKKKKKKKKKKFFFK....",
        ".....KKK............KKK.....",
    ]

    /// 闭眼时换掉的几行（笑眼）
    private static let closedEyesRow = 10
    private static let closedEyes = [
        "..KBBBBBBBBBBBBBBBBBBBBBDK..",
        "..KWBBIIBBBBBBBBBBBBIIBDBK..",
        ".KBWBIBBIBBKKKKKKBBIBBIBDBK.",
        ".KBBBBBBBBKSSSSSSKBBBBBDBDK.",
    ]

    /// 正在往投币口里塞的金币，盖在小猪上面
    private static let coinOrigin = (x: 10, y: 2)
    private static let coin = [
        "..KKKK..",
        ".KYYYYK.",
        "KYWYYYOK",
        "KYWOOYOK",
        "KYYOOYOK",
        "KYYOOYOK",
    ]

    struct Look: Hashable {
        /// 桌宠没有投币口，也没有金币
        var isPet = false
        var hasCoin = false
        var eyesClosed = false
    }

    struct Pixel {
        let x: Int
        let y: Int
        let empty: UInt32
        let lit: UInt32
    }

    struct Sprite {
        /// 会被点亮的格子，按点亮的先后排：从脚底往上，每行从左到右
        let fillable: [Pixel]
        let fixed: [Pixel]

        func litCount(progress: Double) -> Int {
            guard progress.isFinite else { return 0 }
            return Int(min(max(progress, 0), 1) * Double(fillable.count))
        }
    }

    static func sprite(_ look: Look) -> Sprite { sprites[look]! }

    /// 一共只有 8 种样子，启动后算一次
    private static let sprites: [Look: Sprite] = {
        var all: [Look: Sprite] = [:]
        for isPet in [false, true] {
            for hasCoin in [false, true] {
                for eyesClosed in [false, true] {
                    let look = Look(isPet: isPet, hasCoin: hasCoin, eyesClosed: eyesClosed)
                    all[look] = makeSprite(look)
                }
            }
        }
        return all
    }()

    private static func makeSprite(_ look: Look) -> Sprite {
        var grid = art.map(Array.init)
        if look.eyesClosed {
            for (offset, row) in closedEyes.enumerated() {
                grid[closedEyesRow + offset] = Array(row)
            }
        }
        if look.isPet {
            grid = grid.map { $0.map { $0 == "L" ? "B" : $0 } }
        } else if look.hasCoin {
            for (dy, row) in coin.enumerated() {
                for (dx, ink) in row.enumerated() where ink != "." {
                    grid[coinOrigin.y + dy][coinOrigin.x + dx] = ink
                }
            }
        }

        var fillable: [Pixel] = []
        var fixed: [Pixel] = []
        for y in grid.indices.reversed() {
            for (x, ink) in grid[y].enumerated() where ink != "." {
                let colors = palette[ink]!
                let pixel = Pixel(x: x, y: y, empty: colors.empty, lit: colors.lit)
                if colors.empty == colors.lit { fixed.append(pixel) } else { fillable.append(pixel) }
            }
        }
        return Sprite(fillable: fillable, fixed: fixed)
    }

    private static let palette: [Character: (empty: UInt32, lit: UInt32)] = [
        "B": (0xFFE9EE, 0xFF9DB5),
        "D": (0xF7CBD6, 0xEE6F92),
        "F": (0xF7CBD6, 0xEE6F92),
        "E": (0xF3B4C4, 0xE85A82),
        "S": (0xFFD3DD, 0xFFC1CF),
        "R": (0xFFB9C9, 0xFF6A8E),
        "K": (0x5A1F38, 0x5A1F38),
        "L": (0x5A1F38, 0x5A1F38),
        "M": (0x5A1F38, 0x5A1F38),
        "I": (0x3A1226, 0x3A1226),
        "W": (0xFFFFFF, 0xFFFFFF),
        "N": (0xA8385C, 0xA8385C),
        "Y": (0xFFD34D, 0xFFD34D),
        "O": (0xF0A020, 0xF0A020),
    ]
}

/// 像素漫画风的小猪。粉色从脚底往上一格一格点亮。
struct PiggyBankFigure: View {
    /// 每格 3 点，正好落在屏幕像素上，边缘才利落
    private static let cell: CGFloat = 3

    var progress: Double
    var filled: Bool
    var isPet = false
    var eyesClosed = false

    var body: some View {
        let sprite = PixelPig.sprite(.init(isPet: isPet, hasCoin: filled && !isPet, eyesClosed: eyesClosed))
        let lit = filled ? sprite.litCount(progress: progress) : 0

        Canvas { context, _ in
            // 同色的格子合成一条路径再填，格子之间不会露缝
            var paths: [UInt32: Path] = [:]
            func add(_ pixel: PixelPig.Pixel, _ color: UInt32) {
                paths[color, default: Path()].addRect(CGRect(
                    x: CGFloat(pixel.x) * Self.cell, y: CGFloat(pixel.y) * Self.cell,
                    width: Self.cell, height: Self.cell
                ))
            }
            for pixel in sprite.fixed { add(pixel, pixel.lit) }
            for (index, pixel) in sprite.fillable.enumerated() {
                add(pixel, index < lit ? pixel.lit : pixel.empty)
            }
            for (color, path) in paths {
                context.fill(path, with: .color(Color(hex: color)), style: FillStyle(antialiased: false))
            }
        }
        .frame(width: CGFloat(PixelPig.columns) * Self.cell, height: CGFloat(PixelPig.rows) * Self.cell)
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
