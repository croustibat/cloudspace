import CoreGraphics

/// Squarified treemap (Bruls, Huizing, van Wijk): one rect per weight, in input order, areas proportional to the
/// weights, together tiling `rect`. Pass weights biggest first for the squarest blocks.
public enum Treemap {
    public static func layout(_ weights: [Double], in rect: CGRect) -> [CGRect] {
        let total = weights.reduce(0) { $0 + max(0, $1) }
        guard total > 0, rect.width > 0, rect.height > 0 else { return weights.map { _ in .zero } }
        let scale = Double(rect.width * rect.height) / total
        let areas = weights.map { max(0, $0) * scale }
        var placed: [CGRect] = []
        var free = rect
        var row: [Double] = []
        for area in areas {
            let side = Double(min(free.width, free.height))
            if row.isEmpty || worst(row + [area], side) <= worst(row, side) {
                row.append(area)
            } else {
                placed += place(row, in: &free)
                row = [area]
            }
        }
        return placed + place(row, in: &free)
    }

    /// Worst aspect ratio of a row laid along a side of length `side`.
    private static func worst(_ row: [Double], _ side: Double) -> Double {
        let sum = row.reduce(0, +)
        guard let biggest = row.max(), let smallest = row.min(), sum > 0, smallest > 0 else { return .infinity }
        return max(side * side * biggest / (sum * sum), sum * sum / (side * side * smallest))
    }

    /// Lays the row along the free rect's shorter side and returns what's left.
    private static func place(_ row: [Double], in free: inout CGRect) -> [CGRect] {
        let sum = row.reduce(0, +)
        guard sum > 0 else { return row.map { _ in CGRect(origin: free.origin, size: .zero) } }
        var rects: [CGRect] = []
        if free.width >= free.height {
            let thickness = sum / Double(free.height)
            var y = Double(free.minY)
            for area in row {
                let h = area / thickness
                rects.append(CGRect(x: Double(free.minX), y: y, width: thickness, height: h))
                y += h
            }
            free = CGRect(x: free.minX + thickness, y: free.minY, width: max(0, free.width - thickness), height: free.height)
        } else {
            let thickness = sum / Double(free.width)
            var x = Double(free.minX)
            for area in row {
                let w = area / thickness
                rects.append(CGRect(x: x, y: Double(free.minY), width: w, height: thickness))
                x += w
            }
            free = CGRect(x: free.minX, y: free.minY + thickness, width: free.width, height: max(0, free.height - thickness))
        }
        return rects
    }
}
