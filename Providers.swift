import Foundation
import Darwin

// The app uses the installed, signed-in CLI. No API keys or account files are read.
final class CodexFeed {
    var receive: (([Meter],String?) -> Void)?
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffer = Data()
    private var pending: Int?
    private var serial = 1
    private var attempt = 0
    private var initialized = false
    private let paths = [
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
        NSHomeDirectory()+"/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
        "/opt/homebrew/bin/codex","/usr/local/bin/codex",NSHomeDirectory()+"/.local/bin/codex"
    ]
    func refresh() {
        guard pending == nil else { return }
        if process?.isRunning != true {
            stop()
            guard let path = paths.first(where:FileManager.default.isExecutableFile(atPath:)) else {
                receive?([], "未找到 Codex 客户端"); return
            }
            let p = Process(), stdin = Pipe(), stdout = Pipe()
            p.executableURL = URL(fileURLWithPath:path)
            p.arguments = ["app-server","--listen","stdio://"]
            p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
            p.environment = env
            p.standardInput = stdin; p.standardOutput = stdout; p.standardError = FileHandle.nullDevice
            process = p; input = stdin.fileHandleForWriting; output = stdout.fileHandleForReading
            output?.readabilityHandler = { [weak self, weak p] handle in
                let chunk = handle.availableData
                if chunk.isEmpty { handle.readabilityHandler = nil }
                DispatchQueue.main.async { [weak self, weak p] in
                    guard let self, let p, self.process === p else { return }
                    if chunk.isEmpty { self.fail("Codex 连接中断"); return }
                    self.consume(chunk)
                }
            }
            do { try p.run() } catch { fail("Codex 启动失败"); return }
            pending = 1
            send(["id":1,"method":"initialize","params":["clientInfo":["name":"quota_ring","title":"余量环","version":"1.3.0"]]])
        } else if initialized {
            serial += 1; pending = serial
            send(["id":serial,"method":"account/rateLimits/read","params":NSNull()])
        }
        attempt += 1
        let ticket = attempt
        DispatchQueue.main.asyncAfter(deadline:.now()+20) { [weak self] in
            guard let self, self.attempt == ticket, self.pending != nil else { return }
            self.fail("Codex 响应超时")
        }
    }
    private func send(_ message: JSON) {
        do {
            var data = try JSONSerialization.data(withJSONObject:message)
            data.append(10)
            try input?.write(contentsOf:data)
        } catch { fail("Codex 连接失败") }
    }
    private func consume(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of:10) {
            let line = buffer.prefix(upTo:end)
            buffer.removeSubrange(...end)
            guard let msg = try? JSONSerialization.jsonObject(with:line) as? JSON else { continue }
            if msg["method"] as? String == "account/rateLimits/updated", let params = msg["params"] as? JSON {
                let meters = Readings.codex(params)
                if !meters.isEmpty { receive?(meters,nil) }
                continue
            }
            guard let id = msg["id"] as? Int, id == pending else { continue }
            pending = nil
            guard let result = msg["result"] as? JSON else {
                if id == 1 { fail("Codex 初始化失败") }
                else { receive?([],"请检查 Codex 登录和网络") }
                continue
            }
            if id == 1 {
                initialized = true; send(["method":"initialized"]); refresh()
            } else {
                let meters = Readings.codex(result)
                receive?(meters, meters.isEmpty ? "Codex 未返回额度" : nil)
            }
        }
    }
    private func fail(_ hint: String) { stop(); receive?([],hint) }
    func stop() {
        let old = process
        process = nil; initialized = false; pending = nil; buffer.removeAll()
        output?.readabilityHandler = nil
        try? input?.close(); input = nil; output = nil
        if let old,old.isRunning { old.terminate() }
    }
}

final class LocalOnly: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
enum GravityFeed {
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.connectionProxyDictionary = [:]
        cfg.httpShouldSetCookies = false; cfg.urlCache = nil; cfg.urlCredentialStorage = nil
        cfg.timeoutIntervalForRequest = 7; cfg.timeoutIntervalForResource = 10
        return URLSession(configuration:cfg,delegate:LocalOnly(),delegateQueue:nil)
    }()
    static func query() async -> ([Meter], String?) {
        let fm = FileManager.default
        var found = false
        for dir in ["antigravity","antigravity-ide"] {
            let base = fm.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/\(dir)/daemon")
            let files = (try? fm.contentsOfDirectory(at:base,includingPropertiesForKeys:[.contentModificationDateKey])) ?? []
            let hubs = files.filter { $0.lastPathComponent.hasPrefix("hub_") && $0.pathExtension == "json" }.sorted {
                (try? $0.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate ?? .distantPast) ?? .distantPast >
                (try? $1.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate ?? .distantPast) ?? .distantPast
            }
            for file in hubs {
                guard let data = try? Data(contentsOf:file), let info = try? JSONSerialization.jsonObject(with:data) as? JSON,
                      let pid = info["pid"] as? Int32, pid > 1, kill(pid,0) == 0,
                      let port = info["httpPort"] as? Int, (1024...65535).contains(port),
                      let token = info["csrfToken"] as? String, !token.isEmpty else { continue }
                var path = [CChar](repeating:0,count:4096)
                guard proc_pidpath(pid,&path,UInt32(path.count)) > 0, String(cString:path).lowercased().contains("antigravity"),
                      URL(fileURLWithPath:String(cString:path)).lastPathComponent.hasPrefix("language_server") else { continue }
                found = true
                guard let url = URL(string:"http://127.0.0.1:\(port)/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary") else { continue }
                var req = URLRequest(url:url)
                req.httpMethod = "POST"; req.httpBody = Data("{}".utf8)
                req.setValue("application/json",forHTTPHeaderField:"Content-Type")
                req.setValue("1",forHTTPHeaderField:"Connect-Protocol-Version")
                req.setValue(token,forHTTPHeaderField:"X-Codeium-Csrf-Token")
                if let (bytes,response) = try? await session.data(for:req), (response as? HTTPURLResponse)?.statusCode == 200,
                   let json = try? JSONSerialization.jsonObject(with:bytes) as? JSON {
                    let meters = Readings.gravity(json)
                    if !meters.isEmpty { return (meters,nil) }
                }
            }
        }
        return ([],found ? "Antigravity 未返回额度" : "请打开 Antigravity")
    }
}
