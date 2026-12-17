import SwiftUI
import UniformTypeIdentifiers
import CrossZipCore

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var targeted=false
    var body: some View {
        VStack(spacing:0) {
            AppHeader(model:model)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    OperationPicker(model:model)
                    SourceSection(model:model,targeted:$targeted)
                    DestinationSection(model:model)
                    if model.operation == .extractRAR {
                        VStack(alignment:.leading,spacing:8) {
                            Text(model.tr("解压密码","Archive password")).font(.headline)
                            SecureField(model.tr("如无密码，留空即可","Leave blank for unencrypted archives"),text:$model.password)
                                .textFieldStyle(.roundedBorder).frame(maxWidth:380)
                            Text(model.tr("分卷包请选首卷，并将所有分卷放在同一目录。","Select the first RAR volume and keep every volume in the same folder."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } else if !model.inputs.isEmpty { PreviewSection(model:model) }
                }.padding(28).disabled(model.busy)
            }
            Divider()
            TaskFooter(model:model)
        }
        .background(Color(nsColor:.windowBackgroundColor))
        .onDrop(of:[UTType.fileURL.identifier],isTargeted:$targeted) { providers in
            guard !model.busy else { return false }
            let batch=DropBatch(count:providers.count) { urls in Task { @MainActor in model.receive(urls) } }
            for p in providers { p.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier) { data,_ in batch.add(data.flatMap { URL(dataRepresentation:$0,relativeTo:nil) }) } }
            return true
        }
    }
}
private struct AppHeader: View {
    let model: AppModel
    var body: some View {
        HStack(spacing:14) {
            Image(systemName:"archivebox.fill").font(.system(size:30)).foregroundStyle(.white)
                .frame(width:56,height:56).background(.blue.gradient,in:RoundedRectangle(cornerRadius:15))
            VStack(alignment:.leading,spacing:5) {
                HStack { Text("CrossZip").font(.title2.bold()); Text(model.tr("本地测试版","Local test")).font(.caption).padding(.horizontal,7).padding(.vertical,3).background(.blue.opacity(0.1),in:Capsule()).foregroundStyle(.blue) }
                Text(model.tr("让 Mac 与 Windows 好好交换文件","Files that travel well between Mac and Windows")).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }.padding(.horizontal,28).padding(.vertical,22)
    }
}
private struct OperationPicker: View {
    @Bindable var model: AppModel
    var body: some View {
        Picker(model.tr("操作","Operation"),selection:Binding(get:{model.operation},set:{model.changeOperation($0)})) {
            Label(model.tr("解压 RAR","Extract RAR"),systemImage:"archivebox").tag(ArchiveOperation.extractRAR)
            Label(model.tr("创建兼容 ZIP","Create ZIP"),systemImage:"doc.badge.plus").tag(ArchiveOperation.createZIP)
            Label(model.tr("转换 ZIP","Convert ZIP"),systemImage:"arrow.triangle.2.circlepath").tag(ArchiveOperation.convertZIP)
        }.pickerStyle(.segmented).controlSize(.large).labelsHidden()
    }
}
private struct SourceSection: View {
    let model: AppModel
    @Binding var targeted: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(model.tr("输入文件","Source files")).font(.headline)
            VStack(spacing:12) {
                Image(systemName:model.inputs.isEmpty ? "square.and.arrow.down":"checkmark.document").font(.system(size:30)).foregroundStyle(.blue)
                Text(model.inputs.isEmpty ? model.tr("拖入文件，或点击选择","Drop files here, or choose files") : model.tr("已选择 \(model.inputs.count) 项","\(model.inputs.count) items selected")).font(.headline)
                Text(model.operation == .createZIP ? model.tr("支持多选文件和文件夹","Choose multiple files and folders"):model.tr("每次处理一个压缩包","One archive at a time")).font(.caption).foregroundStyle(.secondary)
                Button(model.tr("选择文件…","Choose files…"),action:model.selectFiles).controlSize(.large)
            }.frame(maxWidth:.infinity).padding(22)
                .background(targeted ? Color.blue.opacity(0.12):Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:12))
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(.blue.opacity(targeted ? 0.8:0.18),style:StrokeStyle(lineWidth:1,dash:[6,4])))
            if !model.inputs.isEmpty {
                ForEach(model.inputs.prefix(6),id:\.path) { url in
                    Label(url.path,systemImage:"doc").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                if model.inputs.count>6 { Text(model.tr("另有 \(model.inputs.count-6) 项","\(model.inputs.count-6) more items")).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
private struct DestinationSection: View {
    let model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Text(model.tr("输出位置","Output location")).font(.headline)
            HStack {
                Text(model.destination?.path ?? model.tr("选择输入文件后自动建议位置","Choose source files to suggest a location"))
                    .font(.callout).foregroundStyle(model.destination == nil ? .secondary:.primary).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                Spacer()
                Button(model.tr("更改…","Change…"),action:model.selectDestination).disabled(model.inputs.isEmpty)
            }.padding(12).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:8))
        }
    }
}
private struct PreviewSection: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(model.tr("文件名预览","Filename preview")).font(.headline)
                Spacer()
                if model.operation == .convertZIP {
                    Picker(model.tr("未标记的文件名编码","Unmarked filename encoding"),selection:Binding(get: { model.encoding }, set: { model.selectEncoding($0) })) {
                        Text(model.tr("按包内标记 / 手动选择","Archive flags / choose manually")).tag(nil as FilenameEncoding?)
                        ForEach(FilenameEncoding.allCases,id:\.self) { Text($0.rawValue).tag(Optional($0)) }
                    }.frame(maxWidth:350).labelsHidden()
                }
            }
            if model.preparing { HStack { ProgressView().controlSize(.small); Text(model.tr("正在读取文件清单…","Reading file list…")).foregroundStyle(.secondary) } }
            if let preview=model.preview {
                if preview.needsEncoding { Label(model.tr("部分文件名未声明编码，请选择编码并核对预览。","Some names have no encoding flag. Choose an encoding and check the preview."),systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:7) {
                        ForEach(preview.entries) { e in
                            HStack { Image(systemName:e.directory ? "folder":"doc").foregroundStyle(.secondary); Text(e.name).textSelection(.enabled); Spacer(); if e.metadataCandidate { Text(model.tr("Mac 元数据","Mac metadata")).font(.caption2).foregroundStyle(.secondary) } }
                                .font(.caption).frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }.padding(12)
                }.frame(height:145).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:8))
                Text(model.tr("共 \(preview.entries.count) 个条目；文件内容不会转码。","\(preview.entries.count) entries. File contents are never transcoded.")).font(.caption).foregroundStyle(.secondary)
                if !preview.metadataCandidates.isEmpty {
                    Toggle(model.tr("省略以下已识别的 Mac 附属元数据（默认保留）","Omit the following recognized Mac metadata (preserved by default)"),isOn:$model.omitMetadata).font(.callout)
                    ForEach(preview.metadataCandidates) { Text($0.name).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }
}
private struct TaskFooter: View {
    let model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            if model.busy {
                ProgressView(value:model.progress)
                Text(model.currentFile).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            if !model.message.isEmpty {
                Label(model.message,systemImage:model.result == nil ? "info.circle":"checkmark.circle.fill")
                    .font(.callout).foregroundStyle(model.result == nil ? Color.primary:Color.green).textSelection(.enabled)
            }
            HStack {
                Label(model.tr("本地处理 · 原文件保留","Offline · Originals preserved"),systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if model.busy || model.preparing { Button(model.tr("取消","Cancel"),action:model.cancel) }
                if model.result != nil { Button(model.tr("在 Finder 中显示","Show in Finder"),action:model.reveal) }
                Button(model.tr("开始处理","Start"),action:model.start).buttonStyle(.borderedProminent).controlSize(.large).disabled(!model.canRun)
            }
        }.padding(.horizontal,28).padding(.vertical,18)
    }
}
private final class DropBatch: @unchecked Sendable {
    private let lock=NSLock();private var remaining: Int;private var urls: [URL]=[]
    private let completion: @Sendable ([URL])->Void
    init(count: Int,completion: @escaping @Sendable ([URL])->Void) { remaining=count;self.completion=completion }
    func add(_ url: URL?) { lock.lock();if let url { urls.append(url) };remaining-=1;let done=remaining==0;let result=urls;lock.unlock();if done { completion(result) } }
}
