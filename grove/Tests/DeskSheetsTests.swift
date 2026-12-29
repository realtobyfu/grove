import CoreGraphics
import Testing
@testable import grove

/// The sheets on Today: which words they show and where they hang.
struct DeskSheetsTests {
    @Test func textStartsWhereTheReaderStopped() {
        let text = "one two three four\n\nfive six seven eight"
        #expect(DeskSheetText.left(in: text, progress: 0) == "one two three four five six seven eight")
        #expect(DeskSheetText.left(in: text, progress: 0.5) == "five six seven eight")
        #expect(DeskSheetText.left(in: text, progress: 1) == "eight")
        #expect(DeskSheetText.left(in: "  \n", progress: 0.5) == "")
    }

    private func plan(width: CGFloat, heights: [CGFloat]) -> SheetWall.Plan {
        SheetWall.plan(
            width: width, count: heights.count, spacing: 20, rowSpacing: 30,
            leadWidth: 300, minimumWidth: 180, maximumWidth: 230
        ) { index, _ in heights[index] }
    }

    @Test func sheetsHangSideBySideWhileThereIsRoom() {
        let result = plan(width: 900, heights: [500, 200, 400, 300])
        #expect(result.frames[0].width == 300)
        #expect(result.frames.allSatisfy { $0.maxX <= 900 })
        #expect(result.frames.prefix(3).allSatisfy { $0.minY == 0 })
        #expect(result.frames[3].minY == 0)
        #expect(result.size.height == 500)
    }

    @Test func theNextSheetGoesUnderTheShortestColumn() {
        let result = plan(width: 720, heights: [500, 200, 400, 100])
        #expect(result.frames[3].minX == result.frames[1].minX)
        #expect(result.frames[3].minY == 230)
    }

    @Test func aNarrowPageHasOneColumn() {
        let result = plan(width: 280, heights: [100, 100])
        #expect(result.frames[0].width == 280)
        #expect(result.frames[1].minY == 130)
    }
}
