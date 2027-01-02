import Foundation
import Testing
import UIKit
@testable import StudyTimerAndVideo

// 3.1：タイムラプスの途中に普通の速さの動画が混ざったときの、コマの置き場所と Vlog での速さ
struct TimelapseClockTests {
    private func record(_ clock: inout TimelapseClock, seconds: Double, realTime: Bool) -> [Double] {
        var times: [Double] = []
        for _ in 0..<Int(seconds * 30) {
            if let frame = clock.step(gap: 1.0 / 30, isRealTime: realTime) {
                times.append(frame.time)
                clock.advance(by: frame.duration)
            }
        }
        return times
    }

    @Test func mixesRealTimeIntoTimelapse() {
        var clock = TimelapseClock(interval: 5)
        // 1分のタイムラプスは約12コマ＝1.2秒
        var times = record(&clock, seconds: 60, realTime: false)
        #expect((11...13).contains(times.count))
        let before = clock.nextTime
        // 3秒の動画は3秒のまま
        times += record(&clock, seconds: 3, realTime: true)
        #expect(abs(clock.nextTime - before - 3) < 0.01)
        times += record(&clock, seconds: 60, realTime: false)
        #expect(zip(times.dropFirst(), times).allSatisfy { $0 > $1 })

        let moments = RealTimeMoments.ranges(frameTimes: times)
        #expect(moments.count == 1)
        #expect(abs((moments.first?.lowerBound ?? 0) - before) < 0.11)
        #expect(abs((moments.first?.upperBound ?? 0) - before - 3) < 0.11)
    }

    @Test func noMomentsInPlainVideos() {
        #expect(RealTimeMoments.ranges(frameTimes: (0..<100).map { Double($0) / 10 }).isEmpty)
        #expect(RealTimeMoments.ranges(frameTimes: (0..<100).map { Double($0) / 30 }).isEmpty)
    }

    @Test func paceKeepsMomentsAtNormalSpeed() {
        let pace = VlogPace(sourceDuration: 20, outputDuration: 8, moments: [5...8])
        #expect(abs(pace.output(at: 8) - pace.output(at: 5) - 3) < 0.001)
        #expect(abs(pace.output(at: 20) - 8) < 0.001)
        // 混ざっていなければ、これまでどおり均等
        let plain = VlogPace(sourceDuration: 20, outputDuration: 8, moments: [])
        #expect(abs(plain.output(at: 10) - 4) < 0.001)
    }

    @Test func materialStartsWithTheMoment() {
        let times = ReelMaterialPlan.momentTimes(count: 60, duration: 20, moments: [5...8]) ?? []
        #expect(times.count == 60)
        #expect(zip(times.dropFirst(), times).allSatisfy { $0 > $1 })
        #expect((times.first ?? 0) >= 5 && (times.last ?? 99) <= 20)
        #expect(ReelMaterialPlan.momentTimes(count: 60, duration: 20, moments: []) == nil)
    }

    @Test func gaugeMessage() {
        let image = UIImage()
        var arrival = SessionArrival(sessionID: UUID(), image: image, earlier: [3600], current: 3000, goal: 7200)
        #expect(!arrival.reachesGoal)
        #expect(arrival.message == L10n.format("目標まであと%@", WeeklyVlogMaker.durationText(600)))
        arrival.current = 3600
        #expect(arrival.reachesGoal)
        // もう達成している日は、何も出さない
        arrival.earlier = [7200]
        #expect(arrival.message == nil)
        #expect(WeeklyVlogMaker.compactDuration(42120) == "11h 42m")
    }
}
