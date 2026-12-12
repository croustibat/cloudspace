import CoreGraphics
@testable import GroundControl
import Testing

@Suite("Bubble pack layout")
struct BubblePackTests {
    let size = CGSize(width: 640, height: 430)

    /// The real machine's 24 biggest stale projects, in MB.
    let weights: [Double] = [1319, 1091, 694, 237, 144, 120, 109, 87, 87, 87, 86, 83, 74, 53, 52, 45, 39, 34, 34, 31,
                             29, 25, 20, 20]

    @Test func bubblesFitWithoutOverlapping() {
        let bubbles = BubblePack.layout(weights, in: size, gap: 6)
        #expect(bubbles.count == weights.count)
        for b in bubbles {
            #expect(b.center.x - b.radius >= -0.01 && b.center.x + b.radius <= size.width + 0.01)
            #expect(b.center.y - b.radius >= -0.01 && b.center.y + b.radius <= size.height + 0.01)
        }
        for i in bubbles.indices {
            for j in bubbles.indices where j > i {
                let d = hypot(bubbles[i].center.x - bubbles[j].center.x, bubbles[i].center.y - bubbles[j].center.y)
                #expect(d >= bubbles[i].radius + bubbles[j].radius + 5.9, "bubbles \(i) and \(j) overlap or touch")
            }
        }
    }

    @Test func radiiFollowSizeWithAReadableFloor() {
        let bubbles = BubblePack.layout(weights, in: size, minRadiusShare: 0.25)
        let biggest = bubbles[0].radius
        #expect(abs(bubbles[1].radius / biggest - (1091.0 / 1319).squareRoot()) < 0.001)
        #expect(abs(bubbles.last!.radius / biggest - 0.25) < 0.001)
        #expect(bubbles.allSatisfy { $0.radius >= biggest * 0.25 - 0.001 })
        // The pack uses the space: the biggest bubble isn't shrunk to a dot.
        #expect(biggest > 60)
    }

    @Test func edgeCases() {
        #expect(BubblePack.layout([], in: size).isEmpty)
        let one = BubblePack.layout([5], in: size, gap: 0)
        #expect(one[0].center == CGPoint(x: 320, y: 215))
        #expect(abs(one[0].radius - 215) < 0.001)
        #expect(BubblePack.layout([1, 2], in: .zero).allSatisfy { $0.radius == 0 })
        let zeros = BubblePack.layout([0, 0, 3], in: size)
        #expect(zeros.count == 3 && zeros.allSatisfy { $0.radius > 0 })
    }
}
