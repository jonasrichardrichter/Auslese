import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import Auslese

private func asset(_ id: String, at seconds: TimeInterval, burst: String? = nil, pixels: Int = 4000, favorite: Bool = false) -> PhotoAsset {
    PhotoAsset(id: id, creationDate: Date(timeIntervalSinceReferenceDate: seconds), modificationDate: nil,
               pixelWidth: pixels, pixelHeight: pixels * 3 / 4, burstID: burst, isFavorite: favorite)
}

/// Unit vector pointing mostly along `axis`, tilted by `tilt` toward the next axis.
private func print(_ axis: Int, tilt: Float = 0) -> [Float] {
    var v = [Float](repeating: 0, count: 8)
    v[axis] = cos(tilt)
    v[(axis + 1) % 8] = sin(tilt)
    return v
}

private func signals(sharpness: Float = 5, faceSharpness: Float? = nil, eyes: Float? = nil, faces: Int = 0) -> QualitySignals {
    QualitySignals(sharpness: sharpness, exposure: 0.8, aesthetics: 0.2, lensClean: 1, faceCount: faces,
                   faceQuality: faces > 0 ? 0.5 : nil, faceSharpness: faceSharpness, eyesOpen: eyes)
}

struct GrouperTests {
    @Test func linksSimilarShotsAndSeparatesOthers() {
        let items = [
            Grouper.Item(asset: asset("a", at: 0), print: print(0), faces: 0),
            Grouper.Item(asset: asset("b", at: 5), print: print(0, tilt: 0.1), faces: 0),  // distance ≈ 0.1
            Grouper.Item(asset: asset("c", at: 10), print: print(3), faces: 0),  // different scene
            Grouper.Item(asset: asset("d", at: 5000), print: print(0), faces: 0),  // same scene, far later
        ]
        let clusters = Grouper.cluster(items, mode: .balanced)
        #expect(clusters.count == 1)
        #expect(Set(clusters[0].ids) == ["a", "b"])
        #expect(clusters[0].kind == .nearDuplicate)
        #expect(Grouper.cluster(items, mode: .aggressive).first.map { Set($0.ids) } == ["a", "b", "d"])
    }

    @Test func burstsAlwaysGroupAndStrictStaysTight() {
        let items = [
            Grouper.Item(asset: asset("a", at: 0, burst: "B"), print: print(0), faces: 0),
            Grouper.Item(asset: asset("b", at: 1, burst: "B"), print: print(5), faces: 0),
            Grouper.Item(asset: asset("c", at: 10), print: print(0, tilt: 0.45), faces: 0),  // distance ≈ 0.45
        ]
        let strict = Grouper.cluster(items, mode: .strict)
        #expect(strict.count == 1 && Set(strict[0].ids) == ["a", "b"] && strict[0].kind == .burst)
        #expect(Grouper.cluster(items, mode: .balanced).first?.ids.count == 3)
    }

    @Test func blurryFrameFromTheSameMomentJoins() {
        let sharp = Grouper.Item(asset: asset("sharp", at: 0), print: print(0), faces: 0)
        let shaky = Grouper.Item(asset: asset("shaky", at: 1), print: print(0, tilt: 0.45), faces: 0)
        let later = Grouper.Item(asset: asset("later", at: 1), print: print(0, tilt: 0.45), faces: 0)
        #expect(Grouper.cluster([sharp, shaky], mode: .strict).count == 1)
        #expect(Grouper.cluster([sharp, Grouper.Item(asset: asset("later", at: 30), print: later.print, faces: 0)], mode: .strict).isEmpty)
    }

    @Test func samePeopleGetMoreRoom() {
        let a = Grouper.Item(asset: asset("a", at: 0), print: print(0), faces: 2)
        let b = Grouper.Item(asset: asset("b", at: 30), print: print(0, tilt: 0.38), faces: 2)  // ≈ 0.38 > strict 0.35
        #expect(Grouper.cluster([a, b], mode: .strict).count == 1)
        let c = Grouper.Item(asset: asset("c", at: 30), print: print(0, tilt: 0.38), faces: 1)
        #expect(Grouper.cluster([a, c], mode: .strict).isEmpty)
    }
}

struct RankerTests {
    @Test func prefersSharpFaceWithOpenEyesAndExplainsWhy() {
        let members = [
            (asset: asset("blink", at: 0), signals: signals(faceSharpness: 6, eyes: 0.1, faces: 1)),
            (asset: asset("good", at: 1), signals: signals(faceSharpness: 6.2, eyes: 0.3, faces: 1)),
            (asset: asset("soft", at: 2), signals: signals(sharpness: 3.5, faceSharpness: 4, eyes: 0.3, faces: 1)),
        ]
        let ranked = Ranker.rank(members, weights: Preferences().weights)
        #expect(ranked.map(\.id) == ["good", "blink", "soft"] || ranked.map(\.id) == ["good", "soft", "blink"])
        #expect(ranked[0].standing == .best)
        #expect(!ranked[0].reasons.isEmpty)
        #expect(ranked.first { $0.id == "blink" }?.reasons.map(\.text).contains("Eyes closed") == true)
        #expect(ranked.first { $0.id == "soft" }?.reasons.map(\.text).contains("Softer face") == true)
    }

    @Test func tinyDifferencesProduceNoReasons() {
        let members = [
            (asset: asset("a", at: 0), signals: signals(sharpness: 5.0)),
            (asset: asset("b", at: 1), signals: signals(sharpness: 5.05)),
        ]
        let ranked = Ranker.rank(members, weights: Preferences().weights)
        #expect(ranked.allSatisfy { $0.reasons.isEmpty })
        #expect(ranked[1].standing == .good)
    }
}

struct PreferencesTests {
    @Test func learnsWhatTheUserKeeps() {
        // The user keeps the higher-resolution photo even though it is less sharp.
        var preferences = Preferences()
        let members = [
            (asset: asset("big", at: 0, pixels: 8000), signals: signals(sharpness: 4)),
            (asset: asset("small", at: 1, pixels: 2000), signals: signals(sharpness: 5)),
        ]
        let features = Ranker.features(members)
        for _ in 0..<40 { preferences.learn(features: features, kept: [true, false]) }
        #expect(preferences.emphasis(.resolution) == .more)
        #expect(preferences.weights[Signal.sharpness.rawValue] < Signal.sharpness.prior)
        #expect(Ranker.rank(members, weights: preferences.weights)[0].id == "big")
        #expect(preferences.groupingBias > 0)
    }

    @Test func keepingEverythingTightensGrouping() {
        var preferences = Preferences()
        preferences.learn(features: [[0.5], [0.5]], kept: [true, true])
        #expect(preferences.groupingBias < 0)
        #expect(preferences.weights == Preferences().weights)
    }
}

struct StoreTests {
    @Test func roundTripsAnalysesDecisionsAndPreferences() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let analysis = PhotoAnalysis(featurePrint: print(2), signals: signals(faceSharpness: 3, eyes: 0.2, faces: 1))
        await store.save(analysis, id: "x", version: 42)
        await store.setDecisions(["x": Decision(keep: false, committed: false), "y": Decision(keep: true, committed: true)])
        await store.setDecisions(["y": nil])
        var preferences = Preferences()
        preferences.groupingBias = 0.03
        await store.save(preferences)

        let reopened = try Store(directory: directory)
        let cached = await reopened.analyses()["x"]
        #expect(cached?.version == 42)
        #expect(cached?.analysis.featurePrint == print(2))
        #expect(cached?.analysis.signals.eyesOpen == 0.2)
        #expect(await reopened.decisions() == ["x": Decision(keep: false, committed: false)])
        #expect(await reopened.preferences() == preferences)
    }
}

struct MeasurementTests {
    private func image(_ draw: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        draw(context)
        return context.makeImage()!
    }

    @Test func sharpEdgesScoreHigherThanSoftOnes() throws {
        let sharp = image { c in
            for x in stride(from: 0, to: 256, by: 16) { c.setFillColor(gray: x % 32 == 0 ? 1 : 0, alpha: 1); c.fill(CGRect(x: x, y: 0, width: 16, height: 256)) }
        }
        let soft = image { c in
            let gradient = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [0, 1, 1, 1], locations: [0, 1], count: 2)!
            c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 256, y: 0), options: [])
        }
        #expect(try GrayImage(sharp).sharpness() > GrayImage(soft).sharpness() + 2)
    }

    @Test func clippedFramesExposeWorse() throws {
        let mid = image { $0.setFillColor(gray: 0.5, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 256, height: 256)) }
        let blown = image { $0.setFillColor(gray: 1, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 256, height: 256)) }
        #expect(try GrayImage(mid).exposure() > 0.9)
        #expect(try GrayImage(blown).exposure() == 0)
    }

    @Test func eyeOpennessIgnoresHeadTilt() throws {
        let open = [CGPoint(x: 0, y: 0), CGPoint(x: 5, y: 1.5), CGPoint(x: 10, y: 0), CGPoint(x: 5, y: -1.5)]
        let angle = 0.5
        let tilted = open.map { CGPoint(x: $0.x * cos(angle) - $0.y * sin(angle), y: $0.x * sin(angle) + $0.y * cos(angle)) }
        let value = try #require(Analyzer.eyeOpenness(open))
        #expect(abs(value - 0.3) < 0.001)
        #expect(abs(try #require(Analyzer.eyeOpenness(tilted)) - value) < 0.001)
    }
}

struct AnalyzerTests {
    private let wallpapers = "/System/Library/Desktop Pictures/.thumbnails/"

    private func load(_ name: String, _ edit: (CIImage) -> CIImage = { $0 }) throws -> CGImage {
        let image = try #require(CIImage(contentsOf: URL(fileURLWithPath: wallpapers + name)))
        let edited = edit(image)
        return try #require(CIContext().createCGImage(edited, from: edited.extent))
    }

    @Test func editedCopiesStayCloseAndBlurIsNoticed() async throws {
        let original = try await Analyzer.analyze(load("Big Sur Road.heic"))
        let cropped = try await Analyzer.analyze(load("Big Sur Road.heic") { $0.cropped(to: $0.extent.insetBy(dx: $0.extent.width * 0.075, dy: $0.extent.height * 0.075)) })
        let blurred = try await Analyzer.analyze(load("Big Sur Road.heic") { $0.applyingGaussianBlur(sigma: 2).cropped(to: $0.extent) })
        let other = try await Analyzer.analyze(load("Catalina Rock.heic"))

        let balanced = Grouper.parameters(.balanced).threshold
        #expect(Grouper.distance(original.featurePrint, cropped.featurePrint) < balanced)
        #expect(Grouper.distance(original.featurePrint, other.featurePrint) > Grouper.parameters(.aggressive).threshold)
        #expect(blurred.signals.sharpness < original.signals.sharpness - 0.5)
        #expect(original.signals.faceCount == 0 && original.signals.eyesOpen == nil)
    }
}
