import CoreGraphics
import Foundation
import Testing
@testable import Splitframe

struct PolylineTests {
    @Test func decodesGooglesReferenceExample() {
        // From Google's encoded polyline documentation.
        let points = Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@")
        #expect(points.count == 3)
        #expect(abs(points[0].latitude - 38.5) < 1e-9 && abs(points[0].longitude - -120.2) < 1e-9)
        #expect(abs(points[1].latitude - 40.7) < 1e-9 && abs(points[1].longitude - -120.95) < 1e-9)
        #expect(abs(points[2].latitude - 43.252) < 1e-9 && abs(points[2].longitude - -126.453) < 1e-9)
    }

    @Test func emptyAndTruncatedInputDoNotCrash() {
        #expect(Polyline.decode("").isEmpty)
        #expect(Polyline.decode("_p~iF").isEmpty)
    }

    @Test func normalizedPointsFitTheUnitBox() {
        let coords = [Coordinate(latitude: 0, longitude: 0), Coordinate(latitude: 0.01, longitude: 0.02)]
        let (points, aspect) = Polyline.normalizedPoints(coords)
        #expect(points.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        #expect(abs(aspect - 2) < 0.01)
        // North is up: the higher latitude point has the smaller y.
        #expect(points[1].y < points[0].y)
    }
}

struct FormatTests {
    @Test(arguments: [(10020.0, "10.02"), (21100.0, "21.10"), (5030.0, "5.03"), (0.0, "0.00")])
    func kilometers(meters: Double, text: String) {
        #expect(Format.distance(meters, .kilometers) == text)
    }

    @Test(arguments: [(10020.0, "6.23"), (21100.0, "13.11"), (1609.344, "1.00")])
    func miles(meters: Double, text: String) {
        #expect(Format.distance(meters, .miles) == text)
    }

    @Test func elevation() {
        #expect(Format.elevation(86, .kilometers) == "86 m")
        #expect(Format.elevation(86, .miles) == "282 ft")
    }

    @Test(arguments: [(3161, "52:41"), (6728, "1:52:08"), (59, "0:59"), (3600, "1:00:00")])
    func duration(seconds: Int, text: String) {
        #expect(Format.duration(seconds) == text)
    }

    @Test(arguments: [(315.4, "5:15"), (299.6, "5:00"), (59.5, "1:00"), (735.0, "12:15")])
    func pace(secondsPerKm: Double, text: String) {
        #expect(Format.pace(secondsPerKm) == text)
    }

    @Test func relativeDays() throws {
        var device = Calendar(identifier: .gregorian)
        device.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = try #require(device.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 22)))
        func local(_ day: Int, _ month: Int = 12) -> Date {
            Format.utcCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 7, minute: 12))!
        }
        #expect(Format.when(local(5), now: now, calendar: device) == "Today · 7:12 AM")
        #expect(Format.day(local(4), now: now, calendar: device) == "Yesterday")
        #expect(Format.day(local(2), now: now, calendar: device) == "Wed")
        #expect(Format.day(local(26, 11), now: now, calendar: device) == "Nov 26")
    }
}

struct SampleDataTests {
    @Test func loadsShiftedSortedAndComplete() async throws {
        var device = Calendar(identifier: .gregorian)
        device.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        let now = try #require(device.date(from: DateComponents(year: 2027, month: 3, day: 10, hour: 9)))
        let activities = try await SampleActivityProvider(now: now, calendar: device).recentActivities()

        #expect(activities.count == 6)
        #expect(activities.map(\.startDateLocal) == activities.map(\.startDateLocal).sorted(by: >))
        #expect(Format.day(activities[0].startDateLocal, now: now, calendar: device) == "Today")
        #expect(activities.allSatisfy { $0.route.count > 10 })

        let morning = try #require(activities.first)
        #expect(morning.name == "Morning Run")
        #expect(Format.distance(morning.distance, .kilometers) == "10.02")
        #expect(Format.duration(morning.movingTime) == "52:41")
        #expect(morning.stepsPerMinute == 174)
        #expect(morning.fullSplits(.kilometers).count == 10)
        #expect(morning.fastestSplit(.kilometers)?.split == 10)

        // 10.02 km is 6.23 mi: six full miles, the 0.23 mi remainder is dropped.
        #expect(morning.fullSplits(.miles).count == 6)
        #expect(morning.fastestSplit(.miles)?.split == 6)
        let mile = try #require(morning.averagePace(.miles)), km = try #require(morning.averagePace(.kilometers))
        #expect(abs(mile / km - 1.609344) < 1e-9)
    }
}

struct PhotoFramingTests {
    let frame = CGSize(width: 360, height: 640)

    @Test func landscapePhotoFillsTheHeight() {
        let fill = PhotoFraming.fillSize(CGSize(width: 4000, height: 3000), in: frame)
        #expect(fill.height == 640)
        #expect(abs(fill.width - 853.33) < 0.01)
    }

    @Test func offsetStaysInsideThePhoto() {
        let photo = CGSize(width: 4000, height: 3000)
        // At 1×, the photo can slide sideways but not up or down.
        let a = PhotoFraming.clampedOffset(CGSize(width: 900, height: 50), image: photo, scale: 1, in: frame)
        #expect(abs(a.width - 246.67) < 0.01)
        #expect(a.height == 0)
        // At 2×, it can also move up and down by half the extra height.
        let b = PhotoFraming.clampedOffset(CGSize(width: -10, height: -900), image: photo, scale: 2, in: frame)
        #expect(b.width == -10)
        #expect(b.height == -320)
    }
}

struct GraphicDataTests {
    @Test func elevationProfileStartsAtZeroAndSumsSplits() async throws {
        let activities = try await SampleActivityProvider().recentActivities()
        let morning = try #require(activities.first { $0.name == "Morning Run" })
        let profile = morning.elevationProfile(.kilometers)
        #expect(profile.first == 0)
        #expect(profile.count == (morning.splitsMetric?.count ?? 0) + 1)
        #expect(abs(profile.last! - 42) < 1e-9)
    }

    @Test func templatesNeedTheDataTheyDraw() async throws {
        let activities = try await SampleActivityProvider().recentActivities()
        let walk = try #require(activities.first { $0.name == "Evening walk" })
        #expect(!GraphicTemplate.available(for: walk).contains(.heart))
        #expect(GraphicTemplate.available(for: walk).contains(.climb))
        let morning = try #require(activities.first { $0.name == "Morning Run" })
        #expect(GraphicTemplate.available(for: morning) == GraphicTemplate.allCases)
    }
}

struct GraphicLookTests {
    @Test func savesAndLoadsTheLastLook() throws {
        let defaults = try #require(UserDefaults(suiteName: "GraphicLookTests"))
        defaults.removePersistentDomain(forName: "GraphicLookTests")
        #expect(GraphicLook.load(from: defaults) == GraphicLook())

        let look = GraphicLook(template: .climb, style: .paper, size: .square, showTime: false, showPace: true, showElevation: false)
        look.save(to: defaults)
        #expect(GraphicLook.load(from: defaults) == look)
    }

    @Test func sizesExportAt1080Wide() {
        #expect(GraphicSize.allCases.map { $0.designSize.width * 3 } == [1080, 1080, 1080])
        #expect(GraphicSize.post.designSize.height * 3 == 1350)
    }
}
