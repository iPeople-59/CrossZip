import XCTest
import CryptoKit
import Darwin
@testable import CrossZipCore

final class ArchiveTests: XCTestCase {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    var temp: URL!
    override func setUpWithError() throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent("crosszip-test-\(UUID())")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: temp) }
    func fixture(_ name: String) -> URL { repo.appendingPathComponent(".build-local/fixtures/" + name) }
    func output(_ name: String = "result.zip") -> URL { temp.appendingPathComponent(name) }
    func python(_ source: String, _ args: [String]) throws -> String {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); p.arguments = ["-c",source]+args
        let pipe=Pipe(); p.standardOutput=pipe; p.standardError=pipe; try p.run()
        let d=pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus,0,String(decoding:d,as:UTF8.self)); return String(decoding:d,as:UTF8.self)
    }
    func testCreatePreservesBytesUnicodeAndEmptyDirectoriesWithUTF8Headers() throws {
        let dir=output("资料"); try FileManager.default.createDirectory(at:dir.appendingPathComponent("空目录"),withIntermediateDirectories:true)
        try Data([0,1,2,255]).write(to:dir.appendingPathComponent("你好😀.txt")); try Data().write(to:dir.appendingPathComponent("zero"))
        let result=try ArchiveRunner.run(.init(operation:.createZIP,inputs:[dir],destination:output()))
        let text=try python("""
import zipfile,sys,struct
p=sys.argv[1]
with zipfile.ZipFile(p) as z:
 assert z.read('资料/你好😀.txt') == bytes([0,1,2,255])
 assert z.read('资料/zero') == b''
 assert '资料/空目录/' in z.namelist()
 with open(p,'rb') as f:
  for i in z.infolist():
   assert i.flag_bits & 0x800
   f.seek(i.header_offset); h=f.read(30)
   assert struct.unpack_from('<H',h,6)[0] & 0x800
print('verified')
""",[result.path]); XCTAssertTrue(text.contains("verified"))
    }
    func testConvertPreservesNamesBytesAndOriginalArchive() throws {
        let src=fixture("unicode.zip"); let before=try Data(contentsOf:src)
        let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[src],destination:output()))
        _ = try python("import zipfile,sys; a=zipfile.ZipFile(sys.argv[1]); b=zipfile.ZipFile(sys.argv[2]); assert a.namelist()==b.namelist(); assert all(a.read(n)==b.read(n) for n in a.namelist())",[src.path,result.path])
        XCTAssertEqual(try Data(contentsOf:src),before)
    }
    func testLegacyNamesRequireChoiceAndConvertChosenEncoding() throws {
        for (file,enc,name) in [("gb18030.zip",FilenameEncoding.gb18030,"中文.txt"),("big5.zip",.big5,"繁體.txt"),("cp437.zip",.cp437,"café.txt"),("utf-8.zip",.utf8,"中文😀.txt")] {
            let src=fixture(file); XCTAssertTrue(try ZipEngine.inspect(src).needsEncoding)
            XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[src],destination:output(file))))
            let preview=try ZipEngine.inspect(src,encoding:enc); XCTAssertEqual(preview.entries.first?.name,name)
            let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[src],destination:output(file),encoding:enc))
            _ = try python("import zipfile,sys,base64; name=base64.b64decode(sys.argv[2]).decode(); z=zipfile.ZipFile(sys.argv[1]); assert z.namelist()==[name], (z.namelist(),name); assert z.read(name)==b'unchanged\\x00\\xff'",[result.path,Data(name.utf8).base64EncodedString()])
        }
    }
    func testMetadataIdentificationDoesNotRemoveOrdinaryUserFiles() throws {
        let src=fixture("metadata.zip"); let preview=try ZipEngine.inspect(src)
        XCTAssertEqual(preview.metadataCandidates.map(\.name),["__MACOSX/._file.txt"])
        let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[src],destination:output(),omittedIDs:Set(preview.metadataCandidates.map(\.id)),previewSignature:preview.signature))
        _ = try python("import zipfile,sys; n=zipfile.ZipFile(sys.argv[1]).namelist(); assert '__MACOSX/._file.txt' not in n; assert '__MACOSX/user.txt' in n; assert '._ordinary' in n",[result.path])
    }
    func testRejectsUnsafeArchivesWithoutLeavingOutput() throws {
        for file in ["nul.zip","traversal.zip","bad-utf8.zip","symlink.zip","collision.zip","corrupt.zip"] {
            XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture(file)],destination:output())))
            XCTAssertFalse(FileManager.default.fileExists(atPath:output().path),file)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),[])
    }
    func testRejectsSymbolicLinkSource() throws {
        let link=output("link"); try FileManager.default.createSymbolicLink(atPath:link.path,withDestinationPath:"/tmp")
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.createZIP,inputs:[link],destination:output())))
    }
    func testCancellationLeavesNoTemporaryOrFinalOutput() throws {
        let source=output("large.bin"); try Data(repeating:42,count:4*1024*1024).write(to:source)
        let token=CancellationToken()
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.createZIP,inputs:[source],destination:output()),cancellation:token,progress:{ p in if p.fraction > 0 { token.cancel() } })) { XCTAssertEqual($0 as? ArchiveFailure,.cancelled) }
        XCTAssertFalse(FileManager.default.fileExists(atPath:output().path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),["large.bin"])
    }
    func testExistingOutputIsNeverOverwritten() throws {
        try Data("keep".utf8).write(to:output())
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("unicode.zip")],destination:output())))
        XCTAssertEqual(try Data(contentsOf:output()),Data("keep".utf8))
    }
    func testOutputInsideSourceDirectoryIsRejected() throws {
        let dir=output("folder"); try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.createZIP,inputs:[dir],destination:dir.appendingPathComponent("a.zip"))))
    }
    func testStalePreviewIsRejected() throws {
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("unicode.zip")],destination:output(),previewSignature:"changed"))) { XCTAssertEqual($0 as? ArchiveFailure,.sourceChanged) }
    }
    func testEmptyArchiveConversionCreatesValidEmptyZIP() throws {
        let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("empty.zip")],destination:output()))
        _ = try python("import zipfile,sys; assert zipfile.ZipFile(sys.argv[1]).namelist()==[]",[result.path])
    }
    func testASCIIOutputAlsoDeclaresUTF8InBothHeaders() throws {
        let input=output("ascii.txt");try Data("hello".utf8).write(to:input)
        let result=try ArchiveRunner.run(.init(operation:.createZIP,inputs:[input],destination:output()))
        _ = try python("import zipfile,sys,struct; z=zipfile.ZipFile(sys.argv[1]); i=z.infolist()[0]; assert i.flag_bits&0x800; f=open(sys.argv[1],'rb');f.seek(i.header_offset+6);assert struct.unpack('<H',f.read(2))[0]&0x800",[result.path])
    }
    func testUnicodeExtraFieldNeedsNoManualEncoding() throws {
        let preview=try ZipEngine.inspect(fixture("unicode-extra.zip"))
        XCTAssertFalse(preview.needsEncoding);XCTAssertEqual(Data(preview.entries[0].name.utf8),Data("中文😀.txt".utf8))
        let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("unicode-extra.zip")],destination:output()))
        _ = try python("import zipfile,sys;z=zipfile.ZipFile(sys.argv[1]);assert z.read('中文😀.txt')==b'unchanged\\x00\\xff'",[result.path])
    }
    func testCancellationDuringCompressionAndVerificationRemovesStage() throws {
        let input=output("large");try Data(repeating:31,count:2*1024*1024).write(to:input)
        for cutoff in [0.6,0.85] {
            let token=CancellationToken()
            XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.createZIP,inputs:[input],destination:output()),cancellation:token,progress:{p in if p.fraction>=cutoff {token.cancel()} })) {XCTAssertEqual($0 as? ArchiveFailure,.cancelled)}
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),["large"])
        }
    }

    func testUserFileWithAppleDoubleMagicIsNotOfferedForOmission() throws {
        let preview=try ZipEngine.inspect(fixture("metadata-spoof.zip"))
        XCTAssertTrue(preview.metadataCandidates.isEmpty)
    }

    func testDirectoryPayloadIsRejectedRatherThanDiscarded() throws {
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("directory-payload.zip")],destination:output())))
        XCTAssertFalse(FileManager.default.fileExists(atPath:output().path))
    }

    func testPublicationOnProjectVolume() throws {
        let folder=repo.appendingPathComponent(".build-local/publication-\(UUID())")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let dest=folder.appendingPathComponent("result.zip")
        let result=try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("unicode.zip")],destination:dest))
        _ = try python("import zipfile,sys;z=zipfile.ZipFile(sys.argv[1]);assert z.read('资料/你好😀.txt')==b'unchanged\\x00\\xff'",[result.path])
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath:folder.path).contains(where:{$0.hasPrefix(".crosszip-")}))
    }

    func testExternalFallbackCancellationRemovesReservedOutput() throws {
        var fs=statfs();guard statfs(repo.path,&fs)==0 else {throw XCTSkip("No filesystem info")}
        let type=withUnsafeBytes(of:fs.f_fstypename){String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self)}
        guard type=="exfat" else {throw XCTSkip("exFAT fallback-specific test")}
        let folder=repo.appendingPathComponent(".build-local/cancel-publication-\(UUID())")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true);defer {try? FileManager.default.removeItem(at:folder)}
        let token=CancellationToken()
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.convertZIP,inputs:[fixture("unicode.zip")],destination:folder.appendingPathComponent("result.zip")),cancellation:token,progress:{if $0.fraction>0.994 {token.cancel()}})) {XCTAssertEqual($0 as? ArchiveFailure,.cancelled)}
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:folder.path),[])
    }

}
