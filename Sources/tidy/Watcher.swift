import CoreServices
import Foundation
import TidyCore

/// 폴더에 변화가 생기면 잠시 모았다가(디바운스) 한 번 정리한다.
/// 정리할 때는 settleSeconds 동안 크기·수정시각이 그대로인 파일만 옮긴다.
/// 경과일 규칙을 위해 1시간마다 한 번씩도 정리한다.
final class Watcher: @unchecked Sendable {
    let organizer: Organizer
    let log: MoveLog
    let settle: TimeInterval
    let queue = DispatchQueue(label: "tidy.watch")
    var scheduled = false
    var stream: FSEventStreamRef?
    var timer: DispatchSourceTimer?

    init(config: Config, log: MoveLog) {
        organizer = Organizer(config: config)
        self.log = log
        settle = config.settleSeconds ?? 2
    }

    func start() {
        let paths = organizer.config.folders.map { PathTemplate.expandHome($0) }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<Watcher>.fromOpaque(info).takeUnretainedValue().schedule()
        }
        guard let stream = FSEventStreamCreate(kCFAllocatorDefault, callback, &context, paths as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0,
                                               UInt32(kFSEventStreamCreateFlagNoDefer)) else {
            fail("폴더 감시를 시작하지 못했습니다.")
        }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3600, repeating: 3600)
        timer.setEventHandler { [weak self] in self?.schedule() }
        timer.resume()
        self.timer = timer

        say("감시 시작: \(paths.joined(separator: ", "))")
        schedule()
    }

    func schedule(after delay: TimeInterval = 0.5) {
        queue.async {
            guard !self.scheduled else { return }
            self.scheduled = true
            self.queue.asyncAfter(deadline: .now() + delay) { self.pass() }
        }
    }

    private func pass() {
        scheduled = false
        let result = organizer.settledPlan { Thread.sleep(forTimeInterval: settle) }
        if !result.ready.isEmpty {
            do {
                try organizer.apply(result.ready, log: log) { say("실패 \($0)") }
                result.ready.forEach { say(describe($0)) }
            } catch {
                say("기록 저장 실패: \(error)")
            }
        }
        // 아직 쓰는 중인 파일이 있으면 조금 뒤 다시 본다.
        if result.pending { schedule(after: settle) }
    }
}
