import CoreServices
import Foundation
import TidyCore

let usage = """
사용법: tidy <명령> [--config 경로]

  init        예시 설정 파일을 만든다 (~/.config/tidy/rules.json)
  check       설정을 검사하고 지금 정리될 파일을 보여준다 (아무것도 옮기지 않음)
  run         지금 있는 파일을 한 번 정리한다 (--dry-run: 미리보기만)
  watch       폴더를 계속 감시하며 정리한다 (launchd용)
  undo        마지막 정리 묶음을 되돌린다
  log         최근 기록 20개를 보여준다
"""

func stamp() -> String {
    ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime])
}

func say(_ message: String) {
    print("[\(stamp())] \(message)")
    fflush(stdout)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("오류: \(message)\n".utf8))
    exit(1)
}

func describe(_ action: PlannedAction) -> String {
    let target = action.action == .trash ? "휴지통" : (action.destinationDir?.path ?? "?")
    return "[\(action.rule)] \(action.source.lastPathComponent) → \(target)"
}

func loadConfig(_ url: URL) -> Config {
    guard FileManager.default.fileExists(atPath: url.path) else {
        fail("설정 파일이 없습니다: \(url.path)\n'tidy init'으로 예시 파일을 만드세요.")
    }
    let config: Config
    do { config = try Config.load(from: url) } catch { fail("설정 파일을 읽지 못했습니다: \(error)") }
    let errors = config.validate()
    if !errors.isEmpty { fail("설정 오류\n- " + errors.joined(separator: "\n- ")) }
    return config
}

let exampleConfig = """
{
  "folders": ["~/Downloads", "~/Desktop", "~/Downloads/설치파일"],
  "settleSeconds": 2,
  "rules": [
    { "name": "스크린샷", "nameRegex": "^(Screenshot|스크린샷|화면 기록)", "moveTo": "~/Downloads/스크린샷" },
    { "name": "이미지", "ext": ["png", "jpg", "jpeg", "heic", "gif", "webp"], "moveTo": "~/Downloads/이미지" },
    { "name": "문서", "ext": ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "hwp", "hwpx", "txt", "md"], "moveTo": "~/Downloads/문서" },
    { "name": "압축파일", "ext": ["zip", "7z", "rar", "tar", "gz"], "moveTo": "~/Downloads/압축파일" },
    { "name": "오래된 설치파일", "ext": ["dmg", "pkg"], "olderThanDays": 7, "action": "trash" },
    { "name": "설치파일", "ext": ["dmg", "pkg"], "moveTo": "~/Downloads/설치파일" }
  ]
}

"""

// MARK: - 감시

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

// MARK: - 인자 처리

var args = Array(CommandLine.arguments.dropFirst())
var configURL = Config.defaultURL
if let i = args.firstIndex(of: "--config") {
    guard i + 1 < args.count else { fail("--config 뒤에 경로가 필요합니다.") }
    configURL = URL(fileURLWithPath: PathTemplate.expandHome(args[i + 1]))
    args.removeSubrange(i...(i + 1))
}
let dryRun = args.contains("--dry-run")
args.removeAll { $0 == "--dry-run" }
let log = MoveLog(url: MoveLog.defaultURL)

switch args.first {
case "init":
    if FileManager.default.fileExists(atPath: configURL.path) { fail("이미 있습니다: \(configURL.path)") }
    try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(exampleConfig.utf8).write(to: configURL)
    print("만들었습니다: \(configURL.path)")

case "check":
    let plan = Organizer(config: loadConfig(configURL)).plan()
    print("설정 정상. 지금 정리될 파일 \(plan.count)개")
    plan.forEach { print("  " + describe($0)) }

case "run":
    let organizer = Organizer(config: loadConfig(configURL))
    let plan = organizer.plan()
    if dryRun {
        print("미리보기: \(plan.count)개")
        plan.forEach { print("  " + describe($0)) }
    } else {
        let done = try organizer.apply(plan, log: log) { say("실패 \($0)") }
        done.forEach { say("[\($0.rule)] \(($0.from as NSString).lastPathComponent) → \($0.to)") }
        print("\(done.count)개 정리함. 되돌리려면 'tidy undo'")
    }

case "undo":
    let restored = try log.undoLastBatch { say("되돌리기 실패 \($0)") }
    restored.forEach { print("되돌림: \(($0.to as NSString).lastPathComponent) → \($0.from)") }
    print(restored.isEmpty ? "되돌릴 기록이 없습니다." : "\(restored.count)개 되돌림")

case "log":
    for entry in try log.entries().suffix(20) {
        print("\(entry.date) [\(entry.rule)] \(entry.from) → \(entry.to)")
    }

case "watch":
    let watcher = Watcher(config: loadConfig(configURL), log: log)
    watcher.start()
    withExtendedLifetime(watcher) { dispatchMain() }

default:
    print(usage)
    exit(args.isEmpty ? 0 : 1)
}
