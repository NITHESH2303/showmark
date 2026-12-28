import CoreGraphics
import Foundation

/// Cheap change detection for screen frames: a dense 256 x 160 luma sample
/// grid per frame (one point every ~5 px of a 1280 px frame); a frame counts
/// as changed when any point moves by more than `threshold`. Returns the
/// changed region in frame pixels. Pure, unit tested.
///
/// The grid used to be 32 x 20 with four points per cell, which missed small
/// changes such as a few typed characters or a label update. ScreenCaptureKit
/// then stops delivering frames for the idle screen, so the brain planned and
/// verified on a frame from before the action until something else moved.
public struct FrameGate {
    public static let cols = 256, rows = 160
    public var threshold: Int
    public private(set) var last: [UInt8]?
    /// Where the last `feed` saw changes, as separate `[x, y, w, h]` areas in
    /// frame pixels. The rect `feed` returns is the box around all of them,
    /// which also covers everything in between. Empty when nothing changed;
    /// nil when unknown (first frame, or too scattered to list): then only
    /// that box says where.
    public private(set) var changedRects: [[Int]]?
    // Range seen in each cell since that cell was last reported.
    private var low: [UInt8] = []
    private var high: [UInt8] = []

    public init(threshold: Int = 6) { self.threshold = threshold }

    /// Sample a luma grid from 32-bit BGRA (or RGBA) pixels.
    public static func grid(bytes: UnsafeRawPointer, width: Int, height: Int, bytesPerRow: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: cols * rows)
        let p = bytes.assumingMemoryBound(to: UInt8.self)
        // Sample at cell centers so a cell's point is not always its first pixel.
        let xs = (0..<cols).map { min(width - 1, ($0 * width + width / 2) / cols) * 4 }
        for r in 0..<rows {
            let row = p + min(height - 1, (r * height + height / 2) / rows) * bytesPerRow
            for c in 0..<cols {
                let o = xs[c]
                out[r * cols + c] = UInt8((Int(row[o]) * 29 + Int(row[o + 1]) * 150 + Int(row[o + 2]) * 77) >> 8)
            }
        }
        return out
    }

    /// Feed a grid; returns nil when unchanged, else the changed rect
    /// `[x, y, w, h]` in a `width` x `height` frame.
    public mutating func feed(_ grid: [UInt8], width: Int, height: Int) -> [Int]? {
        guard grid.count == Self.rows * Self.cols else {
            reset()
            return [0, 0, width, height]
        }
        guard last != nil else {
            last = grid
            low = grid
            high = grid
            changedRects = nil
            return [0, 0, width, height]
        }
        // Every last-reported sample is already inside its cell's range.
        // An identical grid cannot extend that range. Keep unreported
        // excursions intact in case the next frame reverses direction.
        if grid == last {
            changedRects = []
            return nil
        }
        var box: Cells?
        var changed = [Bool](repeating: false, count: grid.count)
        for i in 0..<grid.count {
            let v = grid[i]
            // A fade or a reversal can span the threshold even if each
            // sample is close to the original value.
            if Int(v) - Int(low[i]) > threshold || Int(high[i]) - Int(v) > threshold {
                low[i] = v
                high[i] = v
                changed[i] = true
                box = Cells(i).joined(box)
            } else {
                low[i] = min(low[i], v)
                high[i] = max(high[i], v)
            }
        }
        guard let box else {
            changedRects = []
            return nil
        }
        last = grid
        let cw = Double(width) / Double(Self.cols), rh = Double(height) / Double(Self.rows)
        func rect(_ b: Cells) -> [Int] {
            let x = Int(Double(b.c0) * cw), y = Int(Double(b.r0) * rh)
            return [x, y, Int(Double(b.c1 + 1) * cw) - x, Int(Double(b.r1 + 1) * rh) - y]
        }
        changedRects = Self.areas(changed)?.map(rect)
        return rect(box)
    }

    /// A block of grid cells: first and last column, first and last row.
    private struct Cells {
        var c0: Int, c1: Int, r0: Int, r1: Int
        init(_ i: Int) {
            c0 = i % FrameGate.cols; c1 = c0
            r0 = i / FrameGate.cols; r1 = r0
        }
        func joined(_ o: Cells?) -> Cells {
            guard let o else { return self }
            var b = self
            b.c0 = min(c0, o.c0); b.c1 = max(c1, o.c1); b.r0 = min(r0, o.r0); b.r1 = max(r1, o.r1)
            return b
        }
    }

    /// More areas than this are not listed: the box around them decides.
    static let maxAreas = 32
    /// Changed cells at most this many cells apart belong to one area.
    static let reach = 2

    /// The blocks around each group of neighbouring changed cells, nil when
    /// there are more than `maxAreas`.
    private static func areas(_ changed: [Bool]) -> [Cells]? {
        var left = changed, found: [Cells] = [], queue: [Int] = []
        for start in 0..<left.count where left[start] {
            if found.count == maxAreas { return nil }
            var area = Cells(start)
            left[start] = false
            queue.append(start)
            while let i = queue.popLast() {
                area = Cells(i).joined(area)
                let r = i / cols, c = i % cols
                for nr in max(0, r - reach)...min(rows - 1, r + reach) {
                    for nc in max(0, c - reach)...min(cols - 1, c + reach) where left[nr * cols + nc] {
                        left[nr * cols + nc] = false
                        queue.append(nr * cols + nc)
                    }
                }
            }
            found.append(area)
        }
        return found
    }

    public mutating func reset() {
        last = nil
        low = []
        high = []
        changedRects = nil
    }
}
