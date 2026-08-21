import Foundation

public struct AnimationDesignDocument: Codable, Equatable, Sendable {
    public static let formatIdentifier = "deskagent-animation-design"
    public static let currentVersion = 1

    public var format: String
    public var version: Int
    public var state: DisplayState
    public var loop: Bool
    public var frames: [AnimationDesignFrame]

    public init(
        state: DisplayState = .working,
        loop: Bool = true,
        frames: [AnimationDesignFrame] = [.blank()]
    ) {
        format = Self.formatIdentifier
        version = Self.currentVersion
        self.state = state
        self.loop = loop
        self.frames = frames
    }

    public func validated() throws -> AnimationDesignDocument {
        guard format == Self.formatIdentifier else {
            throw AnimationDesignValidationError.unsupportedFormat(format)
        }
        guard version == Self.currentVersion else {
            throw AnimationDesignValidationError.unsupportedVersion(version)
        }
        guard !frames.isEmpty else {
            throw AnimationDesignValidationError.noFrames
        }

        var normalized = self
        for frameIndex in frames.indices {
            let frame = frames[frameIndex]
            guard frame.durationMs > 0 else {
                throw AnimationDesignValidationError.invalidDuration(
                    frame: frameIndex,
                    durationMs: frame.durationMs
                )
            }
            guard frame.rows.count == 5 else {
                throw AnimationDesignValidationError.invalidRowCount(
                    frame: frameIndex,
                    actual: frame.rows.count
                )
            }

            for rowIndex in frame.rows.indices {
                let row = frame.rows[rowIndex]
                guard row.count == 5 else {
                    throw AnimationDesignValidationError.invalidColumnCount(
                        frame: frameIndex,
                        row: rowIndex,
                        actual: row.count
                    )
                }
                for columnIndex in row.indices {
                    guard let color = row[columnIndex] else { continue }
                    guard let pixel = RGBPixel(hexString: color) else {
                        throw AnimationDesignValidationError.invalidColor(
                            frame: frameIndex,
                            row: rowIndex,
                            column: columnIndex,
                            value: color
                        )
                    }
                    normalized.frames[frameIndex].rows[rowIndex][columnIndex] = pixel == .off
                        ? nil
                        : pixel.hexString
                }
            }
        }
        return normalized
    }

    public func matrixAnimation() throws -> MatrixAnimation {
        let document = try validated()
        return MatrixAnimation(
            frames: try document.frames.map { try $0.matrixFrame() },
            loops: document.loop
        )
    }

    public var containsSustainedFullWhiteFrame: Bool {
        frames.contains { frame in
            frame.durationMs >= 500
                && frame.rows.flatMap { $0 }.allSatisfy { color in
                    guard let color, let pixel = RGBPixel(hexString: color) else { return false }
                    return pixel == RGBPixel(red: 255, green: 255, blue: 255)
                }
        }
    }
}

public struct AnimationDesignFrame: Codable, Equatable, Sendable {
    public var durationMs: Int
    public var rows: [[String?]]

    public init(durationMs: Int, rows: [[String?]]) {
        self.durationMs = durationMs
        self.rows = rows
    }

    public static func blank(durationMs: Int = 180) -> AnimationDesignFrame {
        AnimationDesignFrame(
            durationMs: durationMs,
            rows: Array(
                repeating: Array(repeating: nil as String?, count: 5),
                count: 5
            )
        )
    }

    public func matrixFrame() throws -> MatrixFrame {
        guard durationMs > 0, rows.count == 5, rows.allSatisfy({ $0.count == 5 }) else {
            throw AnimationDesignValidationError.invalidFrame
        }
        let pixels = try rows.flatMap { $0 }.map { color -> RGBPixel in
            guard let color else { return .off }
            guard let pixel = RGBPixel(hexString: color) else {
                throw AnimationDesignValidationError.invalidFrame
            }
            return pixel
        }
        return MatrixFrame(pixels: pixels, durationMilliseconds: durationMs)
    }
}

public enum AnimationDesignPaletteColor: String, CaseIterable, Codable, Identifiable, Sendable {
    case dimWhite
    case white
    case blue
    case cyan
    case amber
    case green
    case red

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dimWhite: "Dim White"
        case .white: "White"
        case .blue: "Blue"
        case .cyan: "Cyan"
        case .amber: "Amber"
        case .green: "Green"
        case .red: "Red"
        }
    }

    public var pixel: RGBPixel {
        switch self {
        case .dimWhite: RGBPixel(red: 24, green: 24, blue: 24)
        case .white: RGBPixel(red: 255, green: 255, blue: 255)
        case .blue: RGBPixel(red: 0, green: 120, blue: 255)
        case .cyan: RGBPixel(red: 0, green: 220, blue: 255)
        case .amber: RGBPixel(red: 255, green: 120, blue: 0)
        case .green: RGBPixel(red: 0, green: 255, blue: 80)
        case .red: RGBPixel(red: 255, green: 0, blue: 0)
        }
    }
}

public enum AnimationDesignValidationError: Error, Equatable, LocalizedError, Sendable {
    case unsupportedFormat(String)
    case unsupportedVersion(Int)
    case noFrames
    case invalidDuration(frame: Int, durationMs: Int)
    case invalidRowCount(frame: Int, actual: Int)
    case invalidColumnCount(frame: Int, row: Int, actual: Int)
    case invalidColor(frame: Int, row: Int, column: Int, value: String)
    case invalidFrame

    public var errorDescription: String? {
        switch self {
        case let .unsupportedFormat(format):
            "Unsupported animation design format: \(format)."
        case let .unsupportedVersion(version):
            "Unsupported animation design version: \(version)."
        case .noFrames:
            "Add at least one animation frame before exporting."
        case let .invalidDuration(frame, durationMs):
            "Frame \(frame + 1) has an invalid duration of \(durationMs) milliseconds."
        case let .invalidRowCount(frame, actual):
            "Frame \(frame + 1) has \(actual) rows instead of 5."
        case let .invalidColumnCount(frame, row, actual):
            "Frame \(frame + 1), row \(row + 1) has \(actual) pixels instead of 5."
        case let .invalidColor(frame, row, column, value):
            "Frame \(frame + 1), row \(row + 1), column \(column + 1) has an invalid color: \(value)."
        case .invalidFrame:
            "The animation contains an invalid frame."
        }
    }
}

public extension RGBPixel {
    init?(hexString: String) {
        guard hexString.count == 7, hexString.first == "#",
              let value = UInt32(hexString.dropFirst(), radix: 16) else { return nil }
        self.init(
            red: UInt8((value >> 16) & 0xFF),
            green: UInt8((value >> 8) & 0xFF),
            blue: UInt8(value & 0xFF)
        )
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }
}
