import CoreGraphics

/// Packs circles whose areas follow the weights into a rectangle: biggest first, each one placed touching two placed
/// circles at the free spot nearest the centre (an ellipse matching the rectangle's shape), then the whole cluster
/// scaled to fit. Returns one bubble per weight, in input order.
public enum BubblePack {
    public struct Bubble: Equatable, Sendable {
        public var center: CGPoint
        public var radius: CGFloat
    }

    /// - minRadiusShare: smallest radius as a share of the biggest, so small items stay readable.
    /// - gap: space left between bubbles, in points of the final layout.
    public static func layout(_ weights: [Double], in size: CGSize, minRadiusShare: Double = 0.25,
                              gap: Double = 6) -> [Bubble] {
        guard !weights.isEmpty, size.width > 0, size.height > 0 else {
            return weights.map { _ in Bubble(center: .zero, radius: 0) }
        }
        let biggest = max(weights.max() ?? 0, .leastNonzeroMagnitude)
        let radii = weights.map { max(minRadiusShare, (max(0, $0) / biggest).squareRoot()) }
        let aspect = Double(size.width / size.height)
        // The gap is room added around each circle in layout units; how many points that is depends on the final
        // scale, so pack again with a corrected margin until the gap holds (two or three passes).
        var pad = 0.0
        var result = pack(radii, pad: pad, aspect: aspect, size: size)
        for _ in 0..<6 where 2 * pad * result.scale < gap - 0.01 {
            pad = gap / (2 * result.scale) * 1.02
            result = pack(radii, pad: pad, aspect: aspect, size: size)
        }
        return radii.indices.map { i in
            Bubble(center: CGPoint(x: result.centers[i].x * result.scale + result.offset.x,
                                   y: result.centers[i].y * result.scale + result.offset.y),
                   radius: CGFloat(radii[i] * result.scale))
        }
    }

    private static func pack(_ radii: [Double], pad: Double, aspect: Double, size: CGSize)
        -> (centers: [(x: Double, y: Double)], scale: Double, offset: (x: Double, y: Double)) {
        let order = radii.indices.sorted { radii[$0] > radii[$1] }
        var centers = [(x: Double, y: Double)](repeating: (0, 0), count: radii.count)
        var placed: [Int] = []
        func r(_ i: Int) -> Double { radii[i] + pad }
        func fits(_ p: (x: Double, y: Double), _ ri: Double) -> Bool {
            placed.allSatisfy { j in
                let dx = p.x - centers[j].x, dy = p.y - centers[j].y
                return (dx * dx + dy * dy).squareRoot() >= ri + r(j) - 1e-9
            }
        }
        func cost(_ p: (x: Double, y: Double), _ ri: Double) -> Double {
            let ex = p.x / aspect.squareRoot(), ey = p.y * aspect.squareRoot()
            return (ex * ex + ey * ey).squareRoot() + ri
        }
        for i in order {
            let ri = r(i)
            if placed.isEmpty {
                centers[i] = (0, 0)
            } else if placed.count == 1 {
                let j = placed[0]
                centers[i] = aspect >= 1 ? (centers[j].x + r(j) + ri, centers[j].y) : (centers[j].x, centers[j].y + r(j) + ri)
            } else {
                var best: (x: Double, y: Double)?
                var bestCost = Double.infinity
                // ponytail: O(n³) search; fine for the few dozen bubbles shown, too slow past a few hundred.
                for a in placed.indices {
                    for b in placed.indices where b > a {
                        for p in tangentPoints(centers[placed[a]], r(placed[a]) + ri, centers[placed[b]], r(placed[b]) + ri)
                        where fits(p, ri) {
                            let c = cost(p, ri)
                            if c < bestCost { (best, bestCost) = (p, c) }
                        }
                    }
                }
                let right = placed.map { centers[$0].x + r($0) }.max() ?? 0
                centers[i] = best ?? (right + ri, 0)
            }
            placed.append(i)
        }
        // Fit the cluster's bounding box (without the outer margin) into the size, centred.
        let minX = radii.indices.map { centers[$0].x - radii[$0] }.min()!, maxX = radii.indices.map { centers[$0].x + radii[$0] }.max()!
        let minY = radii.indices.map { centers[$0].y - radii[$0] }.min()!, maxY = radii.indices.map { centers[$0].y + radii[$0] }.max()!
        let scale = min(Double(size.width) / (maxX - minX), Double(size.height) / (maxY - minY))
        return (centers, scale, ((Double(size.width) - (maxX - minX) * scale) / 2 - minX * scale,
                                 (Double(size.height) - (maxY - minY) * scale) / 2 - minY * scale))
    }

    /// Where a circle can sit at distance `ra` from `a` and `rb` from `b` (the two circle intersections).
    private static func tangentPoints(_ a: (x: Double, y: Double), _ ra: Double,
                                      _ b: (x: Double, y: Double), _ rb: Double) -> [(x: Double, y: Double)] {
        let dx = b.x - a.x, dy = b.y - a.y
        let d = (dx * dx + dy * dy).squareRoot()
        guard d > 0, d <= ra + rb, d >= abs(ra - rb) else { return [] }
        let along = (ra * ra - rb * rb + d * d) / (2 * d)
        let h = max(0, ra * ra - along * along).squareRoot()
        let mx = a.x + along * dx / d, my = a.y + along * dy / d
        return [(mx + h * dy / d, my - h * dx / d), (mx - h * dy / d, my + h * dx / d)]
    }
}
