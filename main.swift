import AppKit
import Carbon
import SQLite3

let app = NSApplication.shared
let fm = FileManager.default
#if TESTING
  let userRoot = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
#else
  let userRoot = fm.homeDirectoryForCurrentUser
#endif
let base = userRoot.appendingPathComponent("Library/Application Support/Codex Profiles")
let bundle = "/Applications/ChatGPT.app"
let prefs = UserDefaults.standard
func dir(_ n: Int) -> String { base.appendingPathComponent(String(n)).path }
func name(_ n: Int) -> String {
  prefs.string(forKey: "label\(n)") ?? (n == 1 ? "Main" : "Profile \(n)")
}
func instances() -> [Int: NSRunningApplication] {
  var result = [Int: NSRunningApplication]()
  for a in NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex") {
    let paths = homes.map { $0 + stateFile }.filter { fm.fileExists(atPath: $0) }
    guard !paths.isEmpty else { return result }
    let p = Process()
    let out = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    p.arguments = ["-n", "-P", "-a", "-p", String(a.processIdentifier), "-Fn"] + paths
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { continue }
    let files = Set(
      String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(
        separator: "\n"
      ).map(String.init))
    let matches = profiles.active.filter { files.contains("n" + homeFor($0) + stateFile) }
    if matches.count == 1, let index = matches.first { result[index] = a }
  }
  return result
}
let mainHome = userRoot.appendingPathComponent(".codex").path
func launchArguments(home: String, desktop: String) -> [String] {
  [
    "-n", "--env", "CODEX_SQLITE_HOME=" + mainHome, "--env", "CODEX_HOME=" + home, "--env",
    "CODEX_ELECTRON_USER_DATA_PATH=" + desktop, bundle, "--args", "--user-data-dir=" + desktop,
  ]
}
struct ProfileIssue: LocalizedError {
  let errorDescription: String?
  init(_ reason: String) { errorDescription = reason }
}
func prepare(_ home: String) throws {
  let marker = home + "/.shared-local-history-v1"
  let dbPath = home + "/state_5.sqlite"
  if !fm.fileExists(atPath: marker), fm.fileExists(atPath: dbPath) {
    var db: OpaquePointer?
    defer { sqlite3_close(db) }
    var stmt: OpaquePointer?
    defer { sqlite3_finalize(stmt) }
    guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
      sqlite3_prepare_v2(
        db, "SELECT EXISTS(SELECT 1 FROM threads) OR EXISTS(SELECT 1 FROM projects)", -1, &stmt, nil
      ) == SQLITE_OK,
      sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_int(stmt, 0) == 0
    else {
      throw ProfileIssue(
        "This profile may already have local work. Its original data has been left in place.")
    }
  }
  guard fm.fileExists(atPath: mainHome + "/state_5.sqlite") else {
    throw ProfileIssue("Main profile database unavailable.")
  }
  let links = [
    "sessions", "archived_sessions", "thread-writer-locks", "project-metadata-locks", "attachments",
    "generated_images", "worktrees", "session_index.jsonl", "session_index.jsonl.lock",
  ]
  for key in links {
    let src = mainHome + "/" + key
    let dst = home + "/" + key
    guard fm.fileExists(atPath: src) else { continue }
    if let old = try? fm.destinationOfSymbolicLink(atPath: dst) {
      guard old == src else { throw ProfileIssue("Unexpected link at " + dst) }
      continue
    }
    if fm.fileExists(atPath: dst) {
      guard key.hasSuffix("-locks") || (try? fm.contentsOfDirectory(atPath: dst).isEmpty) == true
      else { throw ProfileIssue("Existing data at " + dst + " was preserved.") }
      try fm.moveItem(atPath: dst, toPath: dst + ".before-sharing-" + UUID().uuidString)
    }
    try fm.createSymbolicLink(atPath: dst, withDestinationPath: src)
  }
  if !fm.fileExists(atPath: marker) {
    try Data().write(to: URL(fileURLWithPath: marker), options: .atomic)
  }
}
func homeFor(_ id: Int) -> String { id == 1 ? mainHome : dir(id) + "/home" }
// Stable directory numbers keep old deep links and profile settings intact.
struct ProfileList {
  private(set) var active = [1]
  private(set) var removed = [Int]()
  init() {
    let entries = (try? fm.contentsOfDirectory(atPath: base.path)) ?? []
    for id in Set(entries.compactMap(Int.init)).sorted() where id > 1 {
      guard entries.contains(String(id)),
        (try? fm.attributesOfItem(atPath: dir(id))[.type] as? FileAttributeType) == .typeDirectory
      else { continue }
      if fm.fileExists(atPath: dir(id) + "/.removed") {
        removed.append(id)
      } else {
        active.append(id)
      }
    }
  }
  mutating func add() throws -> Int {
    var id = 2
    while fm.fileExists(atPath: dir(id)) { id += 1 }
    try fm.createDirectory(
      at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try fm.createDirectory(
      atPath: dir(id), withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    active.append(id)
    active.sort()
    return id
  }
  mutating func remove(_ id: Int) throws {
    guard id != 1, active.contains(id) else {
      throw ProfileIssue("Main must stay available for shared history.")
    }
    try Data().write(to: URL(fileURLWithPath: dir(id) + "/.removed"), options: .withoutOverwriting)
    active.removeAll { $0 == id }
    removed.append(id)
    removed.sort()
  }
  mutating func restore(_ id: Int) throws {
    guard removed.contains(id) else { return }
    try fm.removeItem(atPath: dir(id) + "/.removed")
    removed.removeAll { $0 == id }
    active.append(id)
    active.sort()
  }
  func next(_ current: Int) -> Int? {
    let ready = active.filter {
      $0 != current && ($0 == 1 || fm.fileExists(atPath: homeFor($0) + "/auth.json"))
    }
    return ready.first { $0 > current } ?? ready.first
  }
}
var profiles = ProfileList()
var homes: [String] { profiles.active.map(homeFor) }

typealias Object = [String: Any]
let sharedKeys = [
  "local-projects", "project-order", "thread-project-assignments", "pinned-project-ids",
  "pinned-thread-ids", "project-appearances", "sidebar-project-thread-orders",
  "thread-project-membership-host-ids", "projectless-thread-ids",
  "app-server-project-id-by-legacy-project-id-by-host",
]
let stateFile = "/.codex-global-state.sqlite"
func query(_ db: OpaquePointer?, _ sql: String) throws -> [[String]] {
  var s: OpaquePointer?
  defer { sqlite3_finalize(s) }
  guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else {
    throw ProfileIssue("Could not read the Codex database.")
  }
  var result = [[String]]()
  while true {
    let rc = sqlite3_step(s)
    if rc == SQLITE_DONE { return result }
    guard rc == SQLITE_ROW else { throw ProfileIssue("Codex database busy. Try again shortly.") }
    result.append(
      (0..<sqlite3_column_count(s)).map {
        sqlite3_column_text(s, $0).map { String(cString: $0) } ?? ""
      })
  }
}
func readRows(_ path: String, _ sql: String) throws -> [[String]] {
  var db: OpaquePointer?
  defer { sqlite3_close(db) }
  guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
    throw ProfileIssue("Cannot open " + path)
  }
  sqlite3_busy_timeout(db, 500)
  return try query(db, sql)
}
let idsKey = "app-server-project-id-by-legacy-project-id-by-host"
let ledger = base.appendingPathComponent("project-sync-v1.json")
func snapshot(_ home: String) throws -> Object {
  let keys = sharedKeys.map { "'" + $0 + "'" }.joined(separator: ",")
  let rows = try readRows(
    home + stateFile,
    "SELECT key,value FROM settings WHERE scope='global' AND key IN (" + keys + ")")
  var state = Object()
  for row in rows {
    let v = try JSONSerialization.jsonObject(with: Data(row[1].utf8))
    if row[0] == idsKey {
      state[idsKey] = (v as? Object)?["local:" + home] as? Object ?? [:]
    } else {
      state[row[0]] = v
    }
  }
  guard state["local-projects"] is Object else {
    throw ProfileIssue("Project list unavailable. No changes applied.")
  }
  return state
}
func same(_ x: Any?, _ y: Any?) -> Bool {
  if x == nil || y == nil { return x == nil && y == nil }
  return (x as? NSObject)?.isEqual(y) == true
}
// Apply only edits made since this profile last loaded its own sidebar.
// A stale window that still lists a deleted project is not an addition.
func delta(_ initial: Object, _ old: Object, _ now: Object) -> Object {
  var out = initial
  for k in sharedKeys where !same(old[k], now[k]) {
    if old[k] is Object || now[k] is Object {
      let before = old[k] as? Object ?? [:]
      let after = now[k] as? Object ?? [:]
      var dict = out[k] as? Object ?? [:]
      for id in Set(before.keys).union(after.keys) where !same(before[id], after[id]) {
        if k == "local-projects" && before[id] != nil && dict[id] == nil { continue }
        dict[id] = after[id]
      }
      out[k] = dict
    } else {
      let before = old[k] as? [String] ?? []
      let after = now[k] as? [String] ?? []
      let cur = out[k] as? [String] ?? []
      let allowed = Set(cur).union(Set(after).subtracting(before))
      let fresh = after.filter { allowed.contains($0) }
      let known = Set(before + after)
      out[k] = fresh + cur.filter { !known.contains($0) }
    }
  }
  let projects = out["local-projects"] as? Object ?? [:]
  let removed = Set((old["local-projects"] as? Object ?? [:]).keys).subtracting(projects.keys)
  for key in ["project-order", "pinned-project-ids"] {
    if let list = out[key] as? [String] { out[key] = list.filter { !removed.contains($0) } }
  }
  if let assignments = out["thread-project-assignments"] as? Object {
    out["thread-project-assignments"] = assignments.filter { entry in
      guard let info = entry.value as? Object, info["projectKind"] as? String == "local",
        let id = info["projectId"] as? String
      else { return true }
      return projects[id] != nil
    }
  }
  return out
}
final class ProjectSync {
  var state = Object()
  var prior = [String: Object]()
  var stamps = [String: [Date]]()
  func save() throws {
    try JSONSerialization.data(withJSONObject: ["state": state, "prior": prior]).write(
      to: ledger, options: .atomic)
  }
  func collect(_ preferred: String) throws {
    if prior.isEmpty {
      if fm.fileExists(atPath: ledger.path) {
        guard let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: ledger)) as? Object,
          let saved = raw["state"] as? Object, saved["local-projects"] is Object,
          let snapshots = raw["prior"] as? [String: Object]
        else { throw ProfileIssue("Invalid project sync file") }
        state = saved
        prior = snapshots
      } else {
        try fm.createDirectory(
          at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for h in homes where fm.fileExists(atPath: h + stateFile) { prior[h] = try snapshot(h) }
        guard let initial = prior[mainHome] else {
          throw ProfileIssue("Open ChatGPT and create a local Codex project first.")
        }
        state = initial
        try save()
      }
    }
    var changed = false
    for h in homes.filter({ $0 != preferred }) + [preferred] {
      guard fm.fileExists(atPath: h + stateFile) else { continue }
      let times = ["", "-wal"].map {
        (try? fm.attributesOfItem(atPath: h + stateFile + $0)[.modificationDate] as? Date)
          ?? .distantPast
      }
      if times == stamps[h] { continue }
      let current = try snapshot(h)
      if let previous = prior[h], !same(previous, current) {
        state = delta(state, previous, current)
        changed = true
      }
      prior[h] = current
      stamps[h] = times
    }
    if changed { try save() }
  }
  func stale(_ h: String) -> Bool {
    guard let old = prior[h] else { return false }
    return [
      "local-projects", "project-order", "pinned-project-ids", "pinned-thread-ids",
      "project-appearances", "thread-project-assignments", "sidebar-project-thread-orders",
    ].contains { !same(old[$0], state[$0]) }
  }
}
let syncStore = ProjectSync()
func library(_ preferred: String) throws -> Object {
  try syncStore.collect(preferred)
  return syncStore.state
}
func seedSidebar(_ home: String) throws {
  var data = try library(home)
  guard let projects = data["local-projects"] as? Object else { return }
  let path = home + stateFile
  let backup = home + "/.sidebar-before-sharing.sqlite"
  let existing = fm.fileExists(atPath: path)
  var db: OpaquePointer?
  defer { sqlite3_close(db) }
  guard sqlite3_open(path, &db) == SQLITE_OK else {
    throw ProfileIssue("Cannot open sidebar database")
  }
  sqlite3_busy_timeout(db, 1500)
  func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "''") + "'" }
  func exec(_ sql: String) throws {
    if sqlite3_exec(db, sql, nil, nil, nil) != SQLITE_OK {
      throw ProfileIssue(String(cString: sqlite3_errmsg(db)))
    }
  }
  if existing && !fm.fileExists(atPath: backup) { try exec("VACUUM INTO " + quote(backup)) }
  try exec("BEGIN IMMEDIATE")
  if !existing { try exec("PRAGMA user_version = 1") }
  defer { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) }
  try exec(
    "CREATE TABLE IF NOT EXISTS settings(scope TEXT NOT NULL,key TEXT NOT NULL,value TEXT NOT NULL,PRIMARY KEY(scope,key)) WITHOUT ROWID"
  )
  func put(_ scope: String, _ k: String, _ v: Any) throws {
    let raw = try JSONSerialization.data(
      withJSONObject: v, options: [.sortedKeys, .fragmentsAllowed])
    try exec(
      "INSERT OR REPLACE INTO settings VALUES(" + quote(scope) + "," + quote(k) + ","
        + quote(String(decoding: raw, as: UTF8.self)) + ")")
  }
  if let ids = data[idsKey] as? Object {
    let raw =
      try query(db, "SELECT value FROM settings WHERE scope='global' AND key=" + quote(idsKey))
      .first?.first ?? "{}"
    var map = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? Object ?? [:]
    map["local:" + home] = ids
    data[idsKey] = map
  }
  for (k, v) in data { try put("global", k, v) }
  let order = (data["project-order"] as? [String] ?? []).filter { projects[$0] != nil }.map {
    "codex:project:" + $0
  }
  let scopes = try query(
    db, "SELECT DISTINCT scope FROM settings WHERE scope LIKE 'electron-owner-atoms:%'"
  ).map { $0[0] }
  for scope in Set(scopes + ["electron-owner-atoms:signed-out"]) {
    let raw =
      try query(
        db,
        "SELECT value FROM settings WHERE scope=" + quote(scope)
          + " AND key='unified-sidebar-project-order-v1'"
      ).first?.first ?? "[]"
    var old = try JSONDecoder().decode([String].self, from: Data(raw.utf8))
    old = order + old.filter { !$0.hasPrefix("codex:project:") }
    try put(scope, "unified-sidebar-project-order-v1", old)
    try put(scope, "sidebar-project-list-expanded-v1", true)
  }
  try exec("COMMIT")
  syncStore.prior[home] = try snapshot(home)
  try syncStore.save()
}
struct Chat {
  let id: String, title: String, cwd: String
}
func recent() throws -> [Chat] {
  try readRows(
    mainHome + "/state_5.sqlite",
    "SELECT id,substr(coalesce(nullif(name,''),nullif(title,''),preview),1,90),cwd FROM threads WHERE archived=0 AND coalesce(thread_source,'user')='user' AND source IN ('vscode','cli') ORDER BY coalesce(recency_at_ms,updated_at_ms) DESC"
  ).map {
    Chat(
      id: $0[0], title: $0[1].split(whereSeparator: { $0.isWhitespace }).joined(separator: " "),
      cwd: $0[2])
  }
}

// One short-lived app-server session per check. Resume the goal via its API
// before the destination app opens the thread and takes its writer lock.
final class GoalServer {
  private let process = Process()
  private let input = Pipe()
  private let output = Pipe()
  private var buffer = Data()
  private var sequence = 0

  init(profileHome: String) throws {
    process.executableURL = URL(
      fileURLWithPath: bundle + "/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex")
    process.arguments = ["app-server", "--enable", "goals"]
    let supplied = ProcessInfo.processInfo.environment
    var environment = supplied.filter {
      !$0.key.hasPrefix("CODEX_") && !$0.key.hasPrefix("OPENAI_")
    }
    environment["CODEX_HOME"] = profileHome
    environment["CODEX_SQLITE_HOME"] = mainHome
    process.environment = environment
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    DispatchQueue.global().asyncAfter(deadline: .now() + 15) { [weak process] in
      if let process, process.isRunning { process.terminate() }
    }
    _ = try request(
      "initialize",
      [
        "clientInfo": [
          "name": "codex_account_manager",
          "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "0.3.0",
        ]
      ])
    try send(["method": "initialized"])
  }

  deinit {
    try? input.fileHandleForWriting.close()
    if process.isRunning { process.terminate() }
    process.waitUntilExit()
  }

  private func send(_ message: Object) throws {
    var data = try JSONSerialization.data(withJSONObject: message)
    data.append(10)
    try input.fileHandleForWriting.write(contentsOf: data)
  }

  func request(_ method: String, _ params: Object) throws -> Object {
    sequence += 1
    try send(["id": sequence, "method": method, "params": params])
    while true {
      if let end = buffer.firstIndex(of: 10) {
        let line = Data(buffer[..<end])
        buffer.removeSubrange(...end)
        guard let message = try? JSONSerialization.jsonObject(with: line) as? Object,
          message["id"] as? Int == sequence
        else { continue }
        if let result = message["result"] as? Object { return result }
        throw ProfileIssue("Codex declined " + method + ".")
      }
      let chunk = output.fileHandleForReading.availableData
      guard !chunk.isEmpty else {
        throw ProfileIssue("The Codex app server stopped during " + method + ".")
      }
      buffer.append(chunk)
    }
  }

  func accountEmail() throws -> String? {
    let result = try request("account/read", ["refreshToken": false])
    guard let account = result["account"] as? Object, account["type"] as? String == "chatgpt"
    else { return nil }
    return (account["email"] as? String)?.lowercased()
  }

  func hasUsage() throws -> Bool {
    let result = try request("account/rateLimits/read", ["excludeResetCreditDetails": true])
    return result["ordinaryUsageAllowed"] as? Bool == true
  }

  func resume(_ goal: WatchedGoal) throws {
    let result = try request("thread/goal/get", ["threadId": goal.thread])
    guard let existing = result["goal"] as? Object,
      existing["status"] as? String == "usageLimited",
      goal.currentStatus() == "usage_limited"
    else {
      throw ProfileIssue("The selected goal is no longer paused by the usage limit.")
    }
    let updated = try request(
      "thread/goal/set", ["threadId": goal.thread, "status": "active", "origin": "user"])
    guard (updated["goal"] as? Object)?["status"] as? String == "active" else {
      throw ProfileIssue("Codex did not reactivate the goal.")
    }
  }
}

struct WatchedGoal: Codable, Equatable {
  let thread: String
  let goal: String

  init?(thread: String) {
    guard UUID(uuidString: thread) != nil,
      let row =
        (try? readRows(
          mainHome + "/goals_1.sqlite",
          "SELECT goal_id,status FROM thread_goals WHERE thread_id='\(thread)'"))?.first,
      ["active", "usage_limited"].contains(row[1]), UUID(uuidString: row[0]) != nil
    else { return nil }
    self.thread = thread
    goal = row[0]
  }

  func currentStatus() -> String? {
    guard UUID(uuidString: thread) != nil, UUID(uuidString: goal) != nil else { return nil }
    return
      (try? readRows(
        mainHome + "/goals_1.sqlite",
        "SELECT status FROM thread_goals WHERE thread_id='\(thread)' AND goal_id='\(goal)'"))?
      .first?.first
  }
}

class Switcher: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let menu = NSMenu()
  var last = profiles.active.first(where: { $0 == prefs.integer(forKey: "last") }) ?? 1 {
    didSet {
      prefs.set(last, forKey: "last")
      item.button?.title = " \(last)"
    }
  }
  var opening = Set<Int>()
  var shortcut: EventHotKeyRef?
  var handler: EventHandlerRef?
  var unavailable = false
  let keyID = EventHotKeyID(signature: 0x4350_5246, id: 1)
  func setupShortcut() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let status = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        let owner = Unmanaged<Switcher>.fromOpaque(context).takeUnretainedValue()
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
          id.signature == owner.keyID.signature, id.id == owner.keyID.id
        else { return OSStatus(eventNotHandledErr) }
        owner.cycle()
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    if status != noErr { unavailable = true }
  }
  // Pick the route belonging to this window's signed-in owner, never a
  // different account's route or the globally most recently edited thread.
  func currentThread(_ profile: Int) -> String? {
    let sql = """
      SELECT r.value FROM settings r JOIN settings o
        ON r.scope='electron-owner-atoms:' || json_extract(o.value,'$')
      WHERE o.scope='global' AND o.key='electron-renderer-content-owner'
        AND r.key='desktop-last-route-v1'
      """
    guard let raw = try? readRows(homeFor(profile) + stateFile, sql).first?.first,
      let obj = try? JSONSerialization.jsonObject(
        with: Data(raw.utf8), options: [.fragmentsAllowed]),
      let route = (obj as? String) ?? ((obj as? Object)?["route"] as? String),
      route.hasPrefix("/local/"),
      let parts = URLComponents(string: route),
      !(parts.queryItems ?? []).contains(where: { $0.name == "hostId" && $0.value != "local" }),
      let uuid = UUID(uuidString: String(parts.path.dropFirst(7)))
    else { return nil }
    return uuid.uuidString.lowercased()
  }
  func deliver(_ link: String, to target: NSRunningApplication) throws {
    let event = NSAppleEventDescriptor(
      eventClass: 0x4755_524C, eventID: 0x4755_524C,
      targetDescriptor: NSAppleEventDescriptor(processIdentifier: target.processIdentifier),
      returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
    )
    event.setParam(NSAppleEventDescriptor(string: link), forKeyword: AEKeyword(keyDirectObject))
    _ = try event.sendEvent(options: [.noReply, .neverInteract], timeout: 2)
  }
  var pending: (profile: Int, thread: String)?
  var lastCycle = Date.distantPast
  var handingOff = false
  // Read the kernel's open-file list. A lock file can stay on disk after
  // Codex quits, so its presence alone doesn't tell us whether it's busy.
  func writerProfiles(_ id: String, running: [Int: NSRunningApplication]) -> Set<Int>? {
    guard UUID(uuidString: id) != nil else { return nil }
    let path = mainHome + "/thread-writer-locks/" + id + ".lock"
    if !fm.fileExists(atPath: path) { return [] }
    func lines(_ binary: String, _ args: [String]) -> [String]? {
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: binary)
      p.arguments = args
      p.standardOutput = pipe
      p.standardError = FileHandle.nullDevice
      do { try p.run() } catch { return nil }
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      guard
        p.terminationStatus == 0
          || (binary == "/usr/sbin/lsof" && p.terminationStatus == 1 && data.isEmpty)
      else { return nil }
      return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }
    guard let holders = lines("/usr/sbin/lsof", ["-n", "-P", "-t", path]) else { return nil }
    if holders.isEmpty { return [] }
    guard let tree = lines("/bin/ps", ["-axo", "pid=,ppid="]) else { return nil }
    var parents = [Int32: Int32]()
    for line in tree {
      let nums = line.split(separator: " ").compactMap { Int32($0) }
      if nums.count == 2 { parents[nums[0]] = nums[1] }
    }
    var owners = Set<Int>()
    for holder in holders {
      var pid = Int32(holder) ?? 0
      var owner = 0
      while pid > 1 {
        if let index = running.first(where: { $0.value.processIdentifier == pid })?.key {
          owner = index
          break
        }
        pid = parents[pid] ?? 0
      }
      owners.insert(owner)
    }
    return owners
  }
  var watchedGoal: WatchedGoal? {
    get {
      prefs.data(forKey: "goalHandoff").flatMap {
        try? JSONDecoder().decode(WatchedGoal.self, from: $0)
      }
    }
    set {
      prefs.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "goalHandoff")
      nextGoalCheck = .distantPast
      goalHandoffStatus = nil
    }
  }
  var nextGoalCheck = Date.distantPast
  var goalHandoffStatus: String?
  var checkingGoalAccounts = false
  var exhaustedGoalProfiles: [Int: Date] = [:]

  @objc func watchCurrentGoal() {
    let running = instances()
    let profile = running.first(where: { $0.value.isActive })?.key ?? last
    guard let thread = currentThread(profile), let goal = WatchedGoal(thread: thread) else {
      message(
        "Open a local goal first",
        "Choose an active or usage-limited goal, then enable automatic switching from the menu.")
      return
    }
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    let replacing = watchedGoal != nil && watchedGoal != goal
    alert.messageText = replacing ? "Watch this goal instead?" : "Auto-switch for this goal?"
    alert.informativeText =
      "When a usage limit pauses this goal, the switcher can quit its Codex profile and reopen the same chat under an available account. Use profiles allowed to share this chat. Save drafts before leaving the goal running."
    alert.addButton(withTitle: "Enable Auto-Switch")
    alert.addButton(withTitle: "Cancel")
    if alert.runModal() == .alertFirstButtonReturn {
      exhaustedGoalProfiles = [:]
      watchedGoal = goal
    }
  }

  @objc func stopWatchingGoal() {
    watchedGoal = nil
    exhaustedGoalProfiles = [:]
  }

  private func otherTurnsIdle(
    _ goal: WatchedGoal, profile: Int, running: [Int: NSRunningApplication]
  ) -> Bool {
    guard
      let active = try? readRows(
        mainHome + "/thread_history_1.sqlite",
        "SELECT DISTINCT thread_id FROM thread_turns WHERE status='inProgress' AND completed_at IS NULL"
      )
    else { return false }
    return !active.contains { row in
      guard let id = row.first, id != goal.thread else { return false }
      guard let writers = writerProfiles(id, running: running) else { return true }
      return writers.contains(profile) || writers.contains(0)
    }
  }

  private func goalProfile(_ goal: WatchedGoal, running: [Int: NSRunningApplication]) -> Int? {
    guard let writers = writerProfiles(goal.thread, running: running), writers.count <= 1
    else { return nil }
    if let writer = writers.first { return writer }
    let matching = running.keys.filter { currentThread($0) == goal.thread }
    return matching.count == 1 ? matching.first : nil
  }

  func checkWatchedGoal() {
    guard let goal = watchedGoal, Date() >= nextGoalCheck, opening.isEmpty,
      !handingOff, !checkingGoalAccounts
    else { return }
    switch goal.currentStatus() {
    case "usage_limited": break
    case "complete":
      stopWatchingGoal()
      return
    default:
      goalHandoffStatus = nil
      return
    }
    let running = instances()
    guard let from = goalProfile(goal, running: running), let source = running[from]
    else {
      goalHandoffStatus = "Auto-switch waiting for the goal’s Codex window"
      return
    }
    guard otherTurnsIdle(goal, profile: from, running: running) else {
      goalHandoffStatus = "Auto-switch waiting for other turns to finish"
      return
    }

    exhaustedGoalProfiles[from] = Date().addingTimeInterval(360)
    let eligible = profiles.active.filter {
      $0 != from && running[$0] == nil && (exhaustedGoalProfiles[$0] ?? .distantPast) < Date()
        && ($0 == 1 || fm.fileExists(atPath: homeFor($0) + "/auth.json"))
    }
    let ordered = eligible.filter { $0 > from } + eligible.filter { $0 < from }
    let candidates = ordered.map { ($0, homeFor($0)) }
    let sourceHome = homeFor(from)
    checkingGoalAccounts = true
    nextGoalCheck = Date().addingTimeInterval(300)
    goalHandoffStatus = "Checking account usage…"
    DispatchQueue.global(qos: .utility).async {
      let sourceEmail = try? GoalServer(profileHome: sourceHome).accountEmail()
      let to = candidates.first { _, home in
        guard let sourceEmail,
          let server = try? GoalServer(profileHome: home),
          let email = try? server.accountEmail(), email != sourceEmail
        else { return false }
        return (try? server.hasUsage()) == true
      }?.0
      DispatchQueue.main.async {
        self.checkingGoalAccounts = false
        guard self.watchedGoal == goal, goal.currentStatus() == "usage_limited" else { return }
        guard let to else {
          self.goalHandoffStatus =
            "No alternate account verified available · checking again in 5 min"
          return
        }
        let now = instances()
        guard now[from]?.processIdentifier == source.processIdentifier, now[to] == nil,
          self.goalProfile(goal, running: now) == from, profiles.active.contains(to),
          self.otherTurnsIdle(goal, profile: from, running: now)
        else { return }
        do {
          if to != 1 { try prepare(homeFor(to)) }
          try seedSidebar(homeFor(to))
        } catch {
          self.goalHandoffStatus = "Auto-switch waiting · destination could not be prepared"
          return
        }
        self.beginHandoff(source, from: from, to: to, thread: goal.thread, goal: goal)
      }
    }
  }

  private func reactivateGoal(_ goal: WatchedGoal, destination: Int) {
    let home = homeFor(destination)
    DispatchQueue.global(qos: .utility).async {
      let activated: Bool
      do {
        let server = try GoalServer(profileHome: home)
        try server.resume(goal)
        activated = true
      } catch {
        activated = goal.currentStatus() == "active"
      }
      DispatchQueue.main.async {
        self.handingOff = false
        if activated {
          self.goalHandoffStatus = nil
          self.nextGoalCheck = Date().addingTimeInterval(30)
        } else {
          self.stopWatchingGoal()
          self.goalHandoffStatus = "Use Resume Goal in Codex to continue"
        }
        self.switchTo(destination)
      }
    }
  }
  func cycle() {
    guard opening.isEmpty, !handingOff, Date().timeIntervalSince(lastCycle) > 0.65 else { return }
    let running = instances()
    guard let (active, source) = running.first(where: { $0.value.isActive }) else { return }
    guard let next = profiles.next(active) else {
      show()
      return
    }
    beginHandoff(source, from: active, to: next, thread: currentThread(active))
  }
  @objc func releaseOther(_ sender: NSMenuItem) {
    let running = instances()
    guard let source = running[sender.tag], sender.tag != last, let chat = currentThread(last),
      writerProfiles(chat, running: running) == Set([sender.tag])
    else { return }
    beginHandoff(source, from: sender.tag, to: last, thread: chat)
  }
  func beginHandoff(
    _ source: NSRunningApplication, from: Int, to: Int, thread: String?, resume: Bool = true,
    goal: WatchedGoal? = nil
  ) {
    guard !handingOff, opening.isEmpty, from != to else { return }
    if goal == nil && !prefs.bool(forKey: "confirmedQuit") {
      let alert = NSAlert()
      alert.messageText = "Quit " + name(from) + " and open " + name(to) + "?"
      alert.informativeText =
        "Switching closes this profile, including its other windows. Save your drafts and finish running jobs. Future switches will quit automatically."
      alert.addButton(withTitle: "Switch profiles")
      alert.addButton(withTitle: "Cancel")
      guard alert.runModal() == .alertFirstButtonReturn else { return }
      prefs.set(true, forKey: "confirmedQuit")
    }
    do {
      try syncStore.collect(homeFor(from))
      guard fm.fileExists(atPath: bundle) else {
        throw ProfileIssue("ChatGPT is missing from Applications.")
      }
    } catch {
      message("Couldn’t start the switch", error.localizedDescription)
      return
    }
    lastCycle = Date()
    handingOff = true
    pending = resume ? thread.map { (to, $0) } : nil
    item.button?.title = " \(from)→\(to)"
    guard source.terminate() else {
      cancelHandoff("Codex declined to quit. Finish any prompts and try again.")
      return
    }
    let deadline = Date().addingTimeInterval(45)
    func poll() {
      if Date() >= deadline {
        self.cancelHandoff(
          source.isTerminated
            ? "Another process still has the chat open. Close it there and try again."
            : "Codex is still open. Check for a quit prompt and try again.")
        return
      }
      if source.isTerminated {
        let running = instances()
        if running[from] == nil
          && (thread.map {
            self.writerProfiles($0, running: running)?.subtracting([to]).isEmpty == true
          } ?? true)
        {
          if let goal, self.watchedGoal == goal {
            self.reactivateGoal(goal, destination: to)
          } else {
            self.handingOff = false
            self.switchTo(to)
          }
          return
        }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { poll() }
    }
    poll()
  }
  func cancelHandoff(_ reason: String) {
    pending = nil
    handingOff = false
    item.button?.title = " \(last)"
    message("Switch paused", reason)
  }
  func resumeIfNeeded(_ profile: Int, _ target: NSRunningApplication, launch: Bool) {
    guard let request = pending, request.profile == profile else { return }
    pending = nil
    let generation = lastCycle
    func send() {
      guard generation == self.lastCycle, !target.isTerminated, self.last == profile else { return }
      do {
        try self.deliver("codex://threads/" + request.thread, to: target)
      } catch {
        self.message("Couldn’t reopen this chat", error.localizedDescription)
      }
    }
    if launch {
      handingOff = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
        self.handingOff = false
        send()
      }
    } else {
      send()
    }
  }
  func syncShortcut() {
    defer {
      prefs.set(
        shortcut != nil ? "active" : (unavailable ? "unavailable" : "idle"), forKey: "shortcutState"
      )
    }
    if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.openai.codex" {
      guard shortcut == nil, handler != nil else { return }
      unavailable =
        RegisterEventHotKey(
          UInt32(kVK_ANSI_RightBracket), UInt32(controlKey | optionKey | cmdKey), keyID,
          GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &shortcut) != noErr
    } else if let ref = shortcut {
      UnregisterEventHotKey(ref)
      shortcut = nil
    }
  }
  func onboard() -> Bool {
    if prefs.bool(forKey: "acceptedSharedHistoryV1") { return true }
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "Welcome to Codex Account Manager"
    alert.informativeText =
      "Use the people icon in the menu bar. Main is your existing Codex profile. Choose Add Profile to sign in once, then press ⌃⌥⌘] to switch back with your local chat.\n\nAll profiles share local history, files, and runtime data. Project removals sync too. Only use accounts allowed to share this data. Switching quits the previous profile and can interrupt jobs. Finish tasks and save drafts first.\n\nThis experimental app updates local Codex databases. Back up your data before using it."
    alert.addButton(withTitle: "Continue with shared history")
    alert.addButton(withTitle: "Quit")
    guard alert.runModal() == .alertFirstButtonReturn else { return false }
    guard fm.fileExists(atPath: bundle) else {
      message(
        "ChatGPT is required",
        "Install the ChatGPT Mac app in Applications, then open a local Codex project and launch Codex Account Manager again."
      )
      return false
    }
    do {
      guard fm.fileExists(atPath: mainHome + "/state_5.sqlite") else {
        throw ProfileIssue("Missing local database.")
      }
      try syncStore.collect(mainHome)
    } catch {
      let a = NSAlert()
      a.messageText = "Open a local Codex project first"
      a.informativeText =
        "Sign in to ChatGPT, open a local project in Codex, then reopen Codex Account Manager. If you already have a project, this version of Codex may be incompatible.\n\n"
        + error.localizedDescription
      a.addButton(withTitle: "Open ChatGPT")
      a.addButton(withTitle: "Cancel")
      if a.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(URL(fileURLWithPath: bundle))
      }
      return false
    }
    prefs.set(true, forKey: "acceptedSharedHistoryV1")
    show()
    return true
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    item.button?.image = NSImage(
      systemSymbolName: "person.2.fill", accessibilityDescription: "Codex Account Manager")
    item.button?.imagePosition = .imageLeading
    item.button?.toolTip = "Codex Account Manager"
    menu.delegate = self
    item.menu = menu
    guard onboard() else {
      app.terminate(nil)
      return
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(track), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    let live = instances()
    let current =
      live.first(where: { $0.value.isActive })?.key ?? (live.count == 1 ? live.keys.first! : last)
    last = current
    try? syncStore.collect(homeFor(last))
    Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
      guard let self else { return }
      try? syncStore.collect(homeFor(self.last))
    }
    Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
      self?.checkWatchedGoal()
    }
    setupShortcut()
    syncShortcut()
  }
  @objc func track(_ note: Notification) {
    syncShortcut()
    guard let a = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      a.bundleIdentifier == "com.openai.codex"
    else { return }
    if let n = instances().first(where: { $0.value.processIdentifier == a.processIdentifier })?.key
    {
      last = n
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    show()
    return true
  }
  func show() { DispatchQueue.main.async { self.item.button?.performClick(nil) } }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let running = instances()
    func row(_ title: String, _ action: Selector? = nil, _ tag: Int = 0, _ key: String = "")
      -> NSMenuItem
    {
      let r = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
      r.tag = tag
      r.target = self
      return r
    }
    if handingOff || !opening.isEmpty {
      _ = row("Switching profiles…")
      return
    }
    _ = row("Codex Account Manager")
    if running[last] != nil, running.count > 1, let chat = currentThread(last),
      let writers = writerProfiles(chat, running: running), writers.count == 1,
      let owner = writers.first, owner > 0, owner != last
    {
      _ = row("Quit " + name(owner) + " and Continue Here", #selector(releaseOther(_:)), owner)
      menu.addItem(.separator())
    }
    try? syncStore.collect(homeFor(last))
    for i in profiles.active {
      let suffix =
        opening.contains(i)
        ? "   ·   Opening…"
        : running[i] != nil
          ? (syncStore.stale(homeFor(i)) ? "   ·   Refresh pending" : "   ·   Open")
          : i > 1 && !fm.fileExists(atPath: homeFor(i) + "/auth.json") ? "   ·   Set up" : ""
      let r = row(name(i) + suffix, #selector(selectProfile(_:)), i, i < 10 ? String(i) : "")
      if i > 50 {
        r.title = "\(i)  " + r.title
        continue
      }
      r.image = NSImage(
        systemSymbolName: "\(i).circle" + (i == last ? ".fill" : ""), accessibilityDescription: nil)
    }
    menu.addItem(.separator())
    _ = row("Add Profile…", #selector(addProfile))
    if let next = profiles.next(last) {
      _ = row("Next Profile  →  " + name(next), #selector(selectProfile(_:)), next, "n")
      _ = row(unavailable ? "Shortcut unavailable  ⌃⌥⌘]" : "Quit & Continue in Next Profile   ⌃⌥⌘]")
    }
    if let goalHandoffStatus { _ = row(goalHandoffStatus) }
    if let watchedGoal {
      if currentThread(last) != watchedGoal.thread
        || WatchedGoal(thread: watchedGoal.thread) != watchedGoal
      {
        _ = row("Auto-Switch for Current Goal…", #selector(watchCurrentGoal))
      }
      _ = row("Turn Off Goal Auto-Switch", #selector(stopWatchingGoal))
    } else {
      _ = row("Auto-Switch for Current Goal…", #selector(watchCurrentGoal))
    }
    addLibrary(running)
    menu.addItem(.separator())
    func submenu(_ title: String, _ ids: [Int], _ action: Selector) {
      guard !ids.isEmpty else { return }
      let m = NSMenu(title: title)
      row(title).submenu = m
      for id in ids {
        let r = m.addItem(withTitle: "\(id)  " + name(id), action: action, keyEquivalent: "")
        r.tag = id
        r.target = self
      }
    }
    submenu("Rename Profile", profiles.active, #selector(rename(_:)))
    submenu("Remove Profile", profiles.active.filter { $0 != 1 }, #selector(removeProfile(_:)))
    submenu("Restore Profile", profiles.removed, #selector(restoreProfile(_:)))
    _ = row("How to Switch", #selector(help))
    menu.addItem(.separator())
    _ = row("Quit Switcher", #selector(quit), 0, "q")
  }
  func addLibrary(_ running: [Int: NSRunningApplication]) {
    func entry(_ m: NSMenu, _ label: String, _ link: String? = nil) -> NSMenuItem {
      let r = m.addItem(
        withTitle: label, action: link == nil ? nil : #selector(openLink(_:)), keyEquivalent: "")
      r.representedObject = link
      r.target = self
      return r
    }
    func sub(_ m: NSMenu, _ title: String) -> NSMenu {
      let child = NSMenu(title: title)
      entry(m, title).submenu = child
      return child
    }
    do {
      let data = try library(homeFor(last))
      let chats = try recent()
      let assignments = data["thread-project-assignments"] as? Object ?? [:]
      let projects = data["local-projects"] as? Object ?? [:]
      func chat(_ m: NSMenu, _ c: Chat) {
        let r = entry(
          m, String((c.title.isEmpty ? "Untitled chat" : c.title).prefix(62)),
          "codex://threads/" + c.id)
        r.toolTip = c.cwd
      }
      if let latest = chats.first {
        let r = entry(
          menu, "Resume Latest in " + name(last) + "  ·  " + String(latest.title.prefix(31)),
          "codex://threads/" + latest.id)
        r.toolTip = latest.title
      }
      let recentMenu = sub(menu, "Recent Chats in " + name(last))
      for c in chats.prefix(25) { chat(recentMenu, c) }
      let folders = sub(menu, "Projects in " + name(last))
      var groups = [String: [Chat]]()
      for c in chats {
        if let id = (assignments[c.id] as? Object)?["projectId"] as? String {
          groups[id, default: []].append(c)
        }
      }
      func title(_ id: String) -> String { (projects[id] as? Object)?["name"] as? String ?? id }
      for id in projects.keys.sorted(by: {
        title($0).localizedStandardCompare(title($1)) == .orderedAscending
      }) {
        guard let roots = (projects[id] as? Object)?["rootPaths"] as? [String],
          let root = roots.first
        else { continue }
        let m = sub(folders, title(id))
        var url = URLComponents(string: "codex://new")!
        url.queryItems = [
          URLQueryItem(name: "path", value: root), URLQueryItem(name: "projectId", value: id),
        ]
        _ = entry(m, "New Chat Here", url.string)
        var matches = groups[id] ?? []
        matches += chats.filter { assignments[$0.id] == nil && roots.contains($0.cwd) }
        if !matches.isEmpty { m.addItem(.separator()) }
        for c in matches { chat(m, c) }
      }
    } catch { _ = entry(menu, "Shared library unavailable") }
  }
  @objc func openLink(_ sender: NSMenuItem) {
    guard let link = sender.representedObject as? String, let target = instances()[last] else {
      message("Open a profile first", "Select a profile and try again.")
      return
    }
    do {
      try deliver(link, to: target)
      switchTo(last)
    } catch {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(link, forType: .string)
      message(
        "Couldn’t open the link",
        "Copied the Codex link. You can also search for the conversation in the profile. "
          + error.localizedDescription)
    }
  }

  @objc func quit() { app.terminate(nil) }
  func message(_ title: String, _ detail: String) {
    app.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = title
    a.informativeText = detail
    a.runModal()
  }
  @objc func help() {
    message(
      "Choose a number to switch",
      "1 opens your original ChatGPT desktop profile. Choose Add Profile and sign in once for each additional account. Rename them here to remember which is which.\n\nThe number in the menu bar tracks the last active profile. Press ⌃⌥⌘] while Codex is in front to quit this profile and reopen its current local chat in the next profile after the chat is released. Save drafts and finish running tasks first. Choosing another profile or Next Profile from the menu also quits this profile. The destination keeps its own chat.\n\nAfter switching, open Recent Chats or Projects from this menu to pick up saved work. Project changes sync across profiles. Switching to a stale idle window can relaunch it. Windows holding chat writer locks refresh on their next launch. Finish a turn before continuing it in another profile. Sign-ins and settings stay separate. Files on your Mac are shared. Use the switcher to reopen extra profiles. Quit Switcher leaves ChatGPT running."
    )
  }
  func editLabel(_ id: Int?) -> String? {
    app.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = id == nil ? "Add Profile" : "Rename Profile"
    a.informativeText =
      id == nil
      ? "Choose a label. Opening the new profile quits the current one. Save drafts and finish running tasks first."
      : "Leave the label blank to use the default name."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 270, height: 26))
    field.placeholderString = "Optional name"
    if let id { field.stringValue = name(id) }
    a.accessoryView = field
    a.window.initialFirstResponder = field
    a.addButton(withTitle: id == nil ? "Add and Open" : "Save")
    a.addButton(withTitle: "Cancel")
    guard a.runModal() == .alertFirstButtonReturn else { return nil }
    return String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
  }
  func label(_ id: Int, _ value: String) {
    prefs.set(value.isEmpty ? nil : value, forKey: "label\(id)")
  }
  @objc func addProfile() {
    guard opening.isEmpty, !handingOff, let value = editLabel(nil) else { return }
    do {
      let id = try profiles.add()
      label(id, value)
      let r = NSMenuItem()
      r.tag = id
      selectProfile(r)
    } catch { message("Couldn’t add profile", error.localizedDescription) }
  }
  @objc func rename(_ sender: NSMenuItem) {
    if let value = editLabel(sender.tag) { label(sender.tag, value) }
  }
  @objc func removeProfile(_ sender: NSMenuItem) {
    let id = sender.tag
    guard id > 1, opening.isEmpty, !handingOff else { return }
    guard instances()[id] == nil else {
      message(
        "This profile is open", "Switch to another profile or quit this one before removing it.")
      return
    }
    app.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Remove " + name(id) + "?"
    a.informativeText =
      "This removes the profile from switching and project sync. Its data and saved sign-in stay on this Mac. Use Restore Profile to bring it back. To revoke access, sign out in ChatGPT first."
    a.addButton(withTitle: "Cancel")
    a.addButton(withTitle: "Remove Profile")
    guard a.runModal() == .alertSecondButtonReturn, instances()[id] == nil else { return }
    do {
      try profiles.remove(id)
      if last == id { last = 1 }
    } catch { message("Couldn’t remove profile", error.localizedDescription) }
  }
  @objc func restoreProfile(_ sender: NSMenuItem) {
    do { try profiles.restore(sender.tag) } catch {
      message("Couldn’t restore profile", error.localizedDescription)
    }
  }
  @objc func selectProfile(_ sender: NSMenuItem) {
    guard !handingOff, opening.isEmpty, profiles.active.contains(sender.tag) else { return }
    pending = nil
    let running = instances()
    let from =
      running.first(where: { $0.value.isActive })?.key
      ?? (running[last] != nil ? last : (running.count == 1 ? running.keys.first : nil))
    if let from, from != sender.tag, let source = running[from] {
      beginHandoff(source, from: from, to: sender.tag, thread: currentThread(from), resume: false)
    } else {
      switchTo(sender.tag)
    }
  }
  // Ask only an idle destination to quit, never the source or a writer.
  func idle(_ a: NSRunningApplication) -> Bool {
    guard !a.isActive else { return false }
    func output(_ path: String, _ args: [String]) -> String? {
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: path)
      p.arguments = args
      p.standardOutput = pipe
      p.standardError = FileHandle.nullDevice
      do { try p.run() } catch { return nil }
      let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      return p.terminationStatus == 0 ? String(decoding: bytes, as: UTF8.self) : nil
    }
    guard let tree = output("/bin/ps", ["-axo", "pid=,ppid="]),
      let locks = output("/usr/sbin/lsof", ["-n", "-P", "-F", "pn", "-c", "codex"])
    else { return false }
    var parents = [Int32: Int32]()
    for row in tree.split(separator: "\n") {
      let nums = row.split(separator: " ").compactMap { Int32($0) }
      if nums.count == 2 { parents[nums[0]] = nums[1] }
    }
    var ours = false
    var found = false
    for row in locks.split(separator: "\n") {
      if row.first == "p" {
        var pid = Int32(row.dropFirst()) ?? 0
        while pid > 1 && pid != a.processIdentifier { pid = parents[pid] ?? 0 }
        ours = pid == a.processIdentifier
      } else if ours {
        if row.contains("/thread-writer-locks/") { return false }
        if row.hasSuffix("/state_5.sqlite") { found = true }
      }
    }
    return found && !a.isActive
  }
  func waitForClose(_ i: Int, _ a: NSRunningApplication, _ retries: Int) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
      if a.isTerminated && instances()[i] == nil {
        self.opening.remove(i)
        self.switchTo(i)
      } else if retries > 0 {
        self.waitForClose(i, a, retries - 1)
      } else {
        self.opening.remove(i)
        self.pending = nil
        self.message(
          "Sidebar refresh deferred",
          "Codex did not quit. Your projects are available in the switcher menu.")
      }
    }
  }

  func switchTo(_ i: Int) {
    guard profiles.active.contains(i), !opening.contains(i) else { return }
    do { try syncStore.collect(homeFor(last)) } catch {
      pending = nil
      message("Couldn’t sync projects", error.localizedDescription)
      return
    }
    if let a = instances()[i] {
      if syncStore.stale(homeFor(i)), i != last, idle(a), a.terminate() {
        opening.insert(i)
        waitForClose(i, a, 100)
        return
      }
      a.unhide()
      app.activate()
      app.yieldActivation(to: a)
      a.activate(options: [.activateAllWindows])
      last = i
      resumeIfNeeded(i, a, launch: false)
      return
    }
    do {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      let mainDesktop = fm.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/Codex"
      ).path
      var args = launchArguments(home: mainHome, desktop: mainDesktop)
      p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CODEX_") }
      if i != 1 {
        let home = dir(i) + "/home"
        let desktop = dir(i) + "/desktop"
        for path in [base.path, dir(i), home, desktop] {
          try fm.createDirectory(
            atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try prepare(home)
        args = launchArguments(home: home, desktop: desktop)
      }
      try seedSidebar(homeFor(i))
      p.arguments = args
      try p.run()
      opening.insert(i)
      check(i, 40)
    } catch {
      pending = nil
      message("Couldn’t open " + name(i), error.localizedDescription)
    }
  }
  func check(_ i: Int, _ retries: Int) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      if self.opening.contains(i), let a = instances()[i] {
        self.opening.remove(i)
        self.last = i
        self.resumeIfNeeded(i, a, launch: true)
      } else if retries > 0 {
        self.check(i, retries - 1)
      } else {
        self.opening.remove(i)
        self.pending = nil
        self.message(
          "Couldn’t confirm launch",
          "Check that ChatGPT is installed in Applications and try again.")
      }
    }
  }
}
#if TESTING
  try fm.createDirectory(atPath: mainHome, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: userRoot) }
  let original: Object = [
    "local-projects": ["sample": ["name": "Example"]], "project-order": ["sample"],
  ]
  let empty: Object = ["local-projects": Object(), "project-order": [String]()]
  let cleared = delta(original, original, empty)
  precondition(same(cleared, empty))
  let stale: Object = [
    "local-projects": ["sample": ["name": "Example"], "new": ["name": "New"]],
    "project-order": ["new", "sample"],
  ]
  let edited = delta(cleared, original, stale)
  precondition((edited["project-order"] as? [String]) == ["new"])
  var testDB: OpaquePointer?
  precondition(sqlite3_open(mainHome + stateFile, &testDB) == SQLITE_OK)
  precondition(
    sqlite3_exec(
      testDB,
      #"CREATE TABLE settings(scope TEXT,key TEXT,value TEXT); INSERT INTO settings VALUES('global','local-projects','{"sample":{"name":"Example"}}')"#,
      nil, nil, nil) == SQLITE_OK)
  sqlite3_close(testDB)
  try syncStore.collect(mainHome)
  precondition(profiles.active == [1] && profiles.next(1) == nil)
  for n in 2...12 {
    let newID = try profiles.add()
    precondition(newID == n)
    try fm.createDirectory(atPath: homeFor(n), withIntermediateDirectories: true)
    if n != 3 { try Data().write(to: URL(fileURLWithPath: homeFor(n) + "/auth.json")) }
  }
  try profiles.remove(4)
  profiles = ProfileList()
  precondition(profiles.next(2) == 5 && profiles.next(12) == 1 && profiles.removed == [4])
  let fresh = try profiles.add()
  precondition(fresh == 13 && fm.fileExists(atPath: homeFor(4) + "/auth.json"))
  try profiles.restore(4)
  precondition(profiles.next(2) == 4 && ProfileList().active == Array(1...13))
  do {
    try profiles.remove(1)
    fatalError("Removed Main")
  } catch is ProfileIssue {}
  print("Profile creation, sparse cycling, restore and Main protection passed.")
  try fm.createDirectory(atPath: homes[1], withIntermediateDirectories: true)
  try seedSidebar(homes[1])
  let seeded = try snapshot(homes[1])
  precondition(same(seeded["local-projects"], original["local-projects"]))
  let testThread = UUID().uuidString.lowercased()
  let testGoal = UUID().uuidString.lowercased()
  precondition(sqlite3_open(mainHome + "/goals_1.sqlite", &testDB) == SQLITE_OK)
  func setTestGoal(_ identifier: String, _ status: String) {
    precondition(
      sqlite3_exec(
        testDB,
        "INSERT OR REPLACE INTO thread_goals VALUES ('\(testThread)', '\(identifier)', '\(status)')",
        nil, nil, nil) == SQLITE_OK)
  }
  precondition(
    sqlite3_exec(
      testDB,
      "CREATE TABLE thread_goals(thread_id TEXT PRIMARY KEY, goal_id TEXT, status TEXT)",
      nil, nil, nil) == SQLITE_OK)
  setTestGoal(testGoal, "paused")
  precondition(WatchedGoal(thread: testThread) == nil)
  setTestGoal(testGoal, "active")
  let watched = WatchedGoal(thread: testThread)!
  setTestGoal(testGoal, "usage_limited")
  precondition(watched.currentStatus() == "usage_limited")
  precondition(WatchedGoal(thread: testThread) == watched)
  setTestGoal(UUID().uuidString.lowercased(), "usage_limited")
  precondition(watched.currentStatus() == nil)
  sqlite3_close(testDB)
  print("Goal opt-in, usage pause and replacement checks passed.")
  print("Fresh setup, project sharing and stale deletion checks passed.")
#else
  if CommandLine.arguments.contains("--check") {
    for (i, a) in instances() { print(i, a.processIdentifier, a.isActive) }
    exit(0)
  }
  let delegate = Switcher()
  app.delegate = delegate
  app.setActivationPolicy(.accessory)
  app.run()

#endif
