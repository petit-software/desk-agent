import AgentMatrixProtocol
import XCTest

final class AnimationDesignTests: XCTestCase {
    func testDefaultDesignIsAValidBlankWorkingAnimation() throws {
        let design = try AnimationDesignDocument().validated()

        XCTAssertEqual(design.format, "deskagent-animation-design")
        XCTAssertEqual(design.version, 1)
        XCTAssertEqual(design.state, .working)
        XCTAssertTrue(design.loop)
        XCTAssertEqual(design.frames.count, 1)
        XCTAssertEqual(design.frames[0].durationMs, 180)
        XCTAssertEqual(design.frames[0].rows.count, 5)
        XCTAssertTrue(design.frames[0].rows.allSatisfy { $0.count == 5 })
        XCTAssertTrue(design.frames[0].rows.flatMap { $0 }.allSatisfy { $0 == nil })
    }

    func testValidationNormalizesHexColorsAndBlackPixels() throws {
        var frame = AnimationDesignFrame.blank(durationMs: 240)
        frame.rows[0][0] = "#00aaff"
        frame.rows[4][4] = "#000000"

        let design = try AnimationDesignDocument(
            state: .idle,
            loop: false,
            frames: [frame]
        ).validated()

        XCTAssertEqual(design.frames[0].rows[0][0], "#00AAFF")
        XCTAssertNil(design.frames[0].rows[4][4])
    }

    func testJSONRoundTripPreservesAssignedStateTimingAndInactivePixels() throws {
        var frame = AnimationDesignFrame.blank(durationMs: 360)
        frame.rows[0][2] = "#FF7800"
        frame.rows[4][2] = "#FF7800"
        let design = AnimationDesignDocument(
            state: .needsInput,
            loop: true,
            frames: [frame]
        )

        let data = try JSONEncoder().encode(design)
        let decoded = try JSONDecoder().decode(AnimationDesignDocument.self, from: data)

        XCTAssertEqual(decoded, design)
        XCTAssertNil(decoded.frames[0].rows[0][0])
        XCTAssertEqual(decoded.frames[0].rows[0][2], "#FF7800")
    }

    func testDesignConvertsToExactMatrixAnimation() throws {
        var first = AnimationDesignFrame.blank(durationMs: 100)
        first.rows[1][3] = "#0078FF"
        var second = AnimationDesignFrame.blank(durationMs: 250)
        second.rows[4][0] = "#00FF50"
        let design = AnimationDesignDocument(
            state: .finished,
            loop: false,
            frames: [first, second]
        )

        let animation = try design.matrixAnimation()

        XCTAssertFalse(animation.loops)
        XCTAssertEqual(animation.frames.map(\.durationMilliseconds), [100, 250])
        XCTAssertEqual(animation.frames[0].pixels[8], RGBPixel(red: 0, green: 120, blue: 255))
        XCTAssertEqual(animation.frames[1].pixels[20], RGBPixel(red: 0, green: 255, blue: 80))
        XCTAssertEqual(animation.frames[0].pixels[20], .off)
    }

    func testValidationRejectsMalformedFrames() {
        let badDuration = AnimationDesignDocument(
            frames: [.blank(durationMs: 0)]
        )
        XCTAssertThrowsError(try badDuration.validated()) { error in
            XCTAssertEqual(
                error as? AnimationDesignValidationError,
                .invalidDuration(frame: 0, durationMs: 0)
            )
        }

        let badShape = AnimationDesignDocument(
            frames: [AnimationDesignFrame(durationMs: 100, rows: [[nil]])]
        )
        XCTAssertThrowsError(try badShape.validated()) { error in
            XCTAssertEqual(
                error as? AnimationDesignValidationError,
                .invalidRowCount(frame: 0, actual: 1)
            )
        }
    }

    func testSustainedFullWhiteFrameProducesWarning() {
        let whiteRows = Array(
            repeating: Array(repeating: "#FFFFFF" as String?, count: 5),
            count: 5
        )

        XCTAssertTrue(
            AnimationDesignDocument(
                frames: [AnimationDesignFrame(durationMs: 500, rows: whiteRows)]
            ).containsSustainedFullWhiteFrame
        )
        XCTAssertFalse(
            AnimationDesignDocument(
                frames: [AnimationDesignFrame(durationMs: 150, rows: whiteRows)]
            ).containsSustainedFullWhiteFrame
        )
    }

    func testDesignPaletteMatchesFirmwareColors() {
        XCTAssertEqual(
            AnimationDesignPaletteColor.allCases.map(\.pixel),
            [
                RGBPixel(red: 24, green: 24, blue: 24),
                RGBPixel(red: 255, green: 255, blue: 255),
                RGBPixel(red: 0, green: 120, blue: 255),
                RGBPixel(red: 0, green: 220, blue: 255),
                RGBPixel(red: 255, green: 120, blue: 0),
                RGBPixel(red: 0, green: 255, blue: 80),
                RGBPixel(red: 255, green: 0, blue: 0),
            ]
        )
    }
}
