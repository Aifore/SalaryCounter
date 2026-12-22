import CoreGraphics

/// 判断保存下来的小窗位置还够不够得着。只算矩形，不依赖 AppKit。
enum WindowPlacement {
    /// 至少露出这么多，才点得到、拖得回来
    static let minimumVisible: CGFloat = 24

    /// 贴边、压到 Dock 都算够得着；整个跑到屏幕外（例如拔掉外接屏）才不算。
    static func isReachable(_ frame: CGRect, on visibleFrames: [CGRect]) -> Bool {
        visibleFrames.contains { visible in
            let shown = visible.intersection(frame)
            return !shown.isNull
                && shown.width >= min(minimumVisible, frame.width)
                && shown.height >= min(minimumVisible, frame.height)
        }
    }
}
