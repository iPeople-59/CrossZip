import AppKit
import Observation
import CrossZipCore
import UniformTypeIdentifiers

@MainActor @Observable final class AppModel {
    static let shared=AppModel()
    var operation: ArchiveOperation = .extractRAR
    var inputs: [URL]=[]
    var destination: URL?
    var encoding: FilenameEncoding?
    var password=""
    var preview: ZipPreview?
    var omitMetadata=false
    var busy=false
    var preparing=false
    var progress=0.0
    var currentFile=""
    var message=""
    var result: URL?
    private let language = InterfaceLanguage.system
    @ObservationIgnored private var cancellation: CancellationToken?
    @ObservationIgnored private var generation=UUID()
    func tr(_ zh: String,_ en: String)->String { language.text(zh,en) }
    private func errorMessage(_ error: Error)->String {
        guard let failure=error as? ArchiveFailure else { return tr("文件操作失败：", "File operation failed: ")+error.localizedDescription }
        switch failure {
        case .unsafePath(let n):return tr("不安全或不兼容的名称：", "Unsafe or incompatible name: ")+n
        case .nameConflict(let n):return tr("名称冲突：", "Name conflict: ")+n
        case .unsupported(let n):return tr("暂不支持：", "Unsupported: ")+n
        case .encodingRequired:return tr("请预览并选择文件名编码。", "Preview and choose a filename encoding.")
        case .invalidEncoding(let n):return tr("无法解码文件名：", "Cannot decode filename: ")+n
        case .corrupt(let n):return tr("压缩包损坏或校验失败：", "Archive damaged or checksum failed: ")+n
        case .password:return tr("需要密码或密码错误。", "Password required or incorrect.")
        case .missingVolume:return tr("RAR 分卷缺失或不完整，请从首卷开始并检查同目录的全部分卷。", "Missing or incomplete RAR volume. Select the first volume and check that all volumes are in the same folder.")
        case .cancelled:return tr("已取消，临时结果已清理。", "Cancelled. Temporary output was removed.")
        case .outputExists:return tr("输出已存在，请选择新名称。", "Output already exists. Choose a new name.")
        case .sourceChanged:return tr("源文件已变化，请重新预览。", "Source changed. Preview again.")
        case .io(let n):return tr("文件操作失败：", "File operation failed: ")+n
        }
    }
    var canRun: Bool {
        !busy && !preparing && !inputs.isEmpty && destination != nil &&
        (operation == .extractRAR || (preview != nil && preview?.needsEncoding == false))
    }
    func changeOperation(_ value: ArchiveOperation) {
        guard !busy else { return }; cancellation?.cancel(); generation=UUID()
        operation=value; inputs=[]; destination=nil; preview=nil; encoding=nil; password=""; message=""; result=nil; preparing=false
    }
    func receive(_ urls: [URL], operation: ArchiveOperation? = nil, startImmediately: Bool = false) {
        guard !busy else { message=tr("正在处理任务，请完成或取消后再添加文件。","A task is running. Finish or cancel it before adding files.");return }
        cancellation?.cancel(); generation=UUID(); preparing=false
        if let operation { self.operation=operation }
        var seen=Set<String>()
        inputs=urls.filter { $0.isFileURL && seen.insert($0.standardizedFileURL.path).inserted }
        preview = nil
        message = ""
        result = nil
        encoding = nil
        password = ""
        omitMetadata = false
        if self.operation != .createZIP && inputs.count > 1 {
            inputs = []
            destination = nil
            message = tr("解压或转换每次请选择一个压缩包；分卷包请选择首卷。", "Choose one archive per extraction or conversion. For RAR volumes, select the first volume.")
            return
        }
        chooseDefaultDestination()
        if startImmediately && self.operation == .extractRAR {
            start()
        } else {
            prepare(startImmediately: startImmediately)
        }
    }
    func chooseDefaultDestination() {
        guard let first=inputs.first else { destination=nil;return }
        let stem=inputs.count==1 ? first.deletingPathExtension().lastPathComponent:"Archive"
        let base: String
        switch operation {
        case .extractRAR: base=stem+"-extracted"
        case .createZIP: base=stem+".windows.zip"
        case .convertZIP: base=stem+".compatible.zip"
        }
        let parent=first.deletingLastPathComponent();var candidate=parent.appendingPathComponent(base);var i=2
        while FileManager.default.fileExists(atPath:candidate.path) {
            candidate=parent.appendingPathComponent(operation == .extractRAR ? "\(base)-\(i)" : "\((base as NSString).deletingPathExtension)-\(i).zip"); i+=1
        }
        destination=candidate
    }
    func selectFiles() {
        let p=NSOpenPanel();p.canChooseFiles=true;p.canChooseDirectories=operation == .createZIP;p.allowsMultipleSelection=operation == .createZIP
        p.prompt=tr("选择","Choose")
        if operation == .convertZIP { p.allowedContentTypes=[.zip] }
        if p.runModal() == .OK { receive(p.urls) }
    }
    func selectDestination() {
        let p=NSSavePanel();p.canCreateDirectories=true;p.nameFieldStringValue=destination?.lastPathComponent ?? "Archive.zip"
        p.directoryURL=destination?.deletingLastPathComponent();p.prompt=tr("使用此位置","Use location")
        p.title=operation == .extractRAR ? tr("新建解压目录名称","Name the new extraction folder"):tr("保存 ZIP","Save ZIP")
        if operation != .extractRAR { p.allowedContentTypes=[.zip] }
        if p.runModal() == .OK { destination=p.url;result=nil }
    }
    func selectEncoding(_ value: FilenameEncoding?) {
        encoding = value
        prepare()
    }
    private func prepare(startImmediately: Bool = false) {
        guard !inputs.isEmpty, operation != .extractRAR, !busy else { return }
        cancellation?.cancel();let token=CancellationToken();cancellation=token;let id=UUID();generation=id
        preparing=true;preview=nil;message="";let selected=inputs, enc=encoding, op=operation
        Task { [weak self] in
            let outcome=await Task.detached(priority:.userInitiated) { () -> Result<ZipPreview,Error> in
                Result { op == .convertZIP ? try ZipEngine.inspect(selected[0],encoding:enc,cancellation:token) : try ZipEngine.inspectSources(selected,cancellation:token) }
            }.value
            guard let self, self.generation==id else { return };self.preparing=false
            switch outcome {
            case .success(let p):
                self.preview = p
                if startImmediately && !p.needsEncoding { self.start() }
            case .failure(let e):self.message=self.errorMessage(e) }
        }
    }
    func start() {
        guard canRun, let destination else { return }
        let request=ArchiveRequest(operation:operation,inputs:inputs,destination:destination,password:password,encoding:encoding,
                                   omittedIDs:omitMetadata ? Set(preview?.metadataCandidates.map(\.id) ?? []):[],
                                   previewSignature:operation == .convertZIP ? preview?.signature:nil)
        password="";busy=true;message="";result=nil;progress=0;currentFile=tr("准备中…","Preparing…")
        let token=CancellationToken();cancellation=token
        let relay=ProgressRelay { [weak self] p in Task { @MainActor in
            guard let self, self.busy, self.cancellation === token, !token.isCancelled else { return }
            self.progress = p.fraction
            self.currentFile = self.progressText(p.file)
        } }
        Task { [weak self] in
            let outcome=await Task.detached(priority:.userInitiated) { () -> Result<URL,Error> in
                Result { try ArchiveRunner.run(request,cancellation:token,progress:{relay.send($0)}) }
            }.value
            guard let self else { return };self.busy=false;self.cancellation=nil;self.currentFile=""
            switch outcome {
            case .success(let url):self.result=url;self.progress=1;self.message=self.tr("处理完成，原始文件已保留。","Completed. Original files were preserved.")
            case .failure(let error):self.message=self.errorMessage(error);self.progress=0
            }
        }
    }
    private func progressText(_ value: String)->String {
        if value=="Compressing / 正在压缩" {return tr("正在压缩…","Compressing…")}
        if value=="Saving / 正在保存" {return tr("正在保存…","Saving…")}
        let prefix="Verifying / 正在校验："
        if value.hasPrefix(prefix) {return tr("正在校验：","Verifying: ")+value.dropFirst(prefix.count)}
        return value
    }
    func cancel() { cancellation?.cancel(); if busy { currentFile=tr("正在取消并清理临时文件…","Cancelling and removing temporary files…") } }
    func reveal() { if let result { NSWorkspace.shared.activateFileViewerSelecting([result]) } }
}
private final class ProgressRelay: @unchecked Sendable {
    private let lock=NSLock();private var last=Date.distantPast
    private let handler: @Sendable (ArchiveProgress)->Void
    init(_ handler: @escaping @Sendable (ArchiveProgress)->Void) { self.handler=handler }
    func send(_ p: ArchiveProgress) {
        lock.lock();let now=Date();let send=now.timeIntervalSince(last)>0.08 || p.fraction==1
        if send { last=now }; lock.unlock();if send { handler(p) }
    }
}
