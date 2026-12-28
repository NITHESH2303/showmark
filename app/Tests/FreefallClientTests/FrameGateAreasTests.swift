import Foundation
import Testing
@testable import FreefallClient
@testable import FreefallCore

/// Clicks survive changes elsewhere on the screen: each changed area is judged
/// by itself, not the box around all of them.
@Suite struct FrameGateAreasTests {
    static let w = 1600, h = 900

    /// The history after frame 1 (t = 0) and a frame 2 (t = 1) in which `cells` changed.
    func history(changing cells: [Int]) -> FrameHistory {
        var gate = FrameGate(), history = FrameHistory()
        var grid = [UInt8](repeating: 0, count: FrameGate.cols * FrameGate.rows)
        for seq in 1...2 {
            if seq == 2 { for c in cells { grid[c] = 200 } }
            let box = gate.feed(grid, width: Self.w, height: Self.h)
            history.record(seq: UInt32(seq), ts: Double(seq - 1), changedRect: box ?? [], changedRects: gate.changedRects)
        }
        return history
    }

    func cell(x: Int, y: Int) -> Int {
        (y * FrameGate.rows / Self.h) * FrameGate.cols + x * FrameGate.cols / Self.w
    }

    static let last = FrameGate.cols * FrameGate.rows - 1

    @Test func twoFarChangesDoNotBlockAClickBetweenThem() {
        let h = history(changing: [0, Self.last])
        #expect(!h.isStale(seq: 1, now: 3, point: (800, 450)))
        // each corner itself did change
        #expect(h.isStale(seq: 1, now: 3, point: (5, 5)))
        #expect(h.isStale(seq: 1, now: 3, point: (1595, 895)))
    }

    @Test func aChangeUnderTheClickStillBlocksIt() {
        #expect(history(changing: [cell(x: 800, y: 450)]).isStale(seq: 1, now: 3, point: (800, 450)))
        #expect(history(changing: [0, cell(x: 840, y: 450), Self.last]).isStale(seq: 1, now: 3, point: (800, 450)))
    }

    @Test func aWholeScreenChangeStillBlocksEveryClick() {
        let h = history(changing: Array(0...Self.last))
        for p in [(1, 1), (800, 450), (1599, 899)] { #expect(h.isStale(seq: 1, now: 3, point: p)) }
    }

    @Test func aFrameWithUnknownAreasStillBlocks() {
        var h = FrameHistory()
        h.record(seq: 1, ts: 0, changedRect: [])
        h.record(seq: 2, ts: 1, changedRect: nil)
        #expect(h.isStale(seq: 1, now: 3, point: (800, 450)))
    }

    @Test func nearbyCellsAreOneAreaAndFarOnesAreNot() {
        var gate = FrameGate()
        var grid = [UInt8](repeating: 0, count: FrameGate.cols * FrameGate.rows)
        _ = gate.feed(grid, width: Self.w, height: Self.h)
        for c in [0, 2, 5] { grid[c] = 200 }  // 0 and 2 belong together, 5 is 3 cells further
        _ = gate.feed(grid, width: Self.w, height: Self.h)
        #expect(gate.changedRects?.count == 2)
        _ = gate.feed(grid, width: Self.w, height: Self.h)
        #expect(gate.changedRects == [])
    }

    @Test func tooManyAreasFallBackToTheOneBox() {
        let cells = (0..<33).map { $0 * 5 } + [Self.last]
        let h = history(changing: cells)
        #expect(h.entries.last?.changedRects == nil)
        #expect(h.isStale(seq: 1, now: 3, point: (800, 450)))
    }
}
