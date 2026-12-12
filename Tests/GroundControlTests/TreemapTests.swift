import CoreGraphics
@testable import GroundControl
import Testing

@Suite("Treemap layout")
struct TreemapTests {
    let bounds = CGRect(x: 0, y: 0, width: 900, height: 520)

    @Test func blocksTileTheAreaInProportionWithoutOverlapping() {
        // The real machine's biggest rules, in MB.
        let weights: [Double] = [3039, 2844, 2503, 1483, 1181, 559, 359, 259, 81, 43]
        let rects = Treemap.layout(weights, in: bounds)
        #expect(rects.count == weights.count)
        let total = weights.reduce(0, +)
        let area = Double(bounds.width * bounds.height)
        for (rect, weight) in zip(rects, weights) {
            #expect(abs(Double(rect.width * rect.height) - area * weight / total) < 1)
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(rect))
        }
        for i in rects.indices {
            for j in rects.indices where j > i {
                let overlap = rects[i].intersection(rects[j])
                #expect(overlap.isNull || overlap.width * overlap.height < 0.01)
            }
        }
        #expect(abs(rects.reduce(0) { $0 + Double($1.width * $1.height) } - area) < 1)
    }

    @Test func blocksStayReadableNotSlivers() {
        let rects = Treemap.layout([5, 4, 3, 2, 2, 1], in: bounds)
        for rect in rects {
            #expect(max(rect.width, rect.height) / min(rect.width, rect.height) < 4)
        }
    }

    @Test func edgeCases() {
        #expect(Treemap.layout([], in: bounds).isEmpty)
        #expect(Treemap.layout([7], in: bounds) == [bounds])
        #expect(Treemap.layout([0, 0], in: bounds) == [.zero, .zero])
        #expect(Treemap.layout([1, 1], in: .zero) == [.zero, .zero])
        let withZero = Treemap.layout([3, 0, 1], in: bounds)
        #expect(withZero.count == 3)
        #expect(withZero[1].width * withZero[1].height == 0)
    }
}
