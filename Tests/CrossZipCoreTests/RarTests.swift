import XCTest
import CryptoKit
@testable import CrossZipCore
final class RarTests: XCTestCase {
    let repo=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    var temp: URL!
    override func setUpWithError() throws { temp=FileManager.default.temporaryDirectory.appendingPathComponent("crosszip-rar-\(UUID())"); try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true) }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at:temp) }
    func fixture(_ name: String) -> URL { repo.appendingPathComponent(".build-local/rarfile-tests/test/files/"+name) }
    func testRAR4And5SolidPasswordHeaderEncryptionAndVolumes() throws {
        for name in ["rar3-solid.rar","rar3-comment-hpsw.rar","rar5-crc.rar","rar5-solid.rar","rar5-psw.rar","rar5-hpsw.rar","rar3-vols.part1.rar","rar3-old.rar","rar5-vols.part1.rar"] {
            let result=try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[fixture(name)],destination:temp.appendingPathComponent(name),password:"password"))
            let file: String, expected: String
            if name.contains("vols") || name=="rar3-old.rar" { file="vols/bigfile.txt"; expected="57613b4a0d18b31472c9abe90780dcaf834f4edf48e79008f027a99710cf3632" }
            else if name.contains("comment") { file="file1.txt"; expected="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" }
            else { file="stest1.txt"; expected="2eaebb4c18cdef7f20089f8a2fa3475bc59c2a193f66e2f1513609a4bef13e22" }
            let data=try Data(contentsOf:result.appendingPathComponent(file))
            XCTAssertEqual(SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined(),expected,name)
        }
    }
    func testWrongPasswordDoesNotPublishOutput() throws {
        let dst=temp.appendingPathComponent("result")
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[fixture("rar5-hpsw.rar")],destination:dst,password:"wrong"))) { XCTAssertEqual($0 as? ArchiveFailure,.password) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),[])
    }
    func testMissingVolumeAndNonFirstVolumeAreRejected() throws {
        let single=temp.appendingPathComponent("rar5-vols.part1.rar")
        try FileManager.default.copyItem(at:fixture("rar5-vols.part1.rar"),to:single)
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[single],destination:temp.appendingPathComponent("result")))) { XCTAssertEqual($0 as? ArchiveFailure,.missingVolume) }
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[fixture("rar5-vols.part2.rar")],destination:temp.appendingPathComponent("result"))))
        XCTAssertFalse(FileManager.default.fileExists(atPath:temp.appendingPathComponent("result").path))
    }
    func testSymbolicLinksAndHardLinksAreRejected() throws {
        for name in ["rar3-symlink-unix.rar","rar5-symlink-unix.rar","rar5-hlink.rar","rar5-evil-symlink-traversal.rar"] {
            XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[fixture(name)],destination:temp.appendingPathComponent("result"))))
            XCTAssertFalse(FileManager.default.fileExists(atPath:temp.appendingPathComponent("result").path))
        }
    }
    func testMissingFinalVolumeWithCompleteFilesIsRejected() throws {
        let f=repo.appendingPathComponent(".build-local/fixtures/boundary.part1.rar")
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[f],destination:temp.appendingPathComponent("result")))) { XCTAssertEqual($0 as? ArchiveFailure,.missingVolume) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),[])
    }
    func testEmbeddedNULInRARNameIsRejectedBeforeCStringConversion() throws {
        let f=repo.appendingPathComponent(".build-local/fixtures/nul.rar")
        XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[f],destination:temp.appendingPathComponent("result"))))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),[])
    }

    func testExtractionOnProjectVolume() throws {
        let folder=repo.appendingPathComponent(".build-local/rar-publication-\(UUID())")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true);defer {try? FileManager.default.removeItem(at:folder)}
        let result=try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[fixture("rar5-crc.rar")],destination:folder.appendingPathComponent("result")))
        let data=try Data(contentsOf:result.appendingPathComponent("stest1.txt"))
        XCTAssertEqual(SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined(),"2eaebb4c18cdef7f20089f8a2fa3475bc59c2a193f66e2f1513609a4bef13e22")
    }

    func testMiddleVolumeGapAndRAR5HeaderNumberGapAreRejected() throws {
        for folder in ["gap","header-gap"] {
            let src=repo.appendingPathComponent(".build-local/fixtures/"+folder+"/boundary.part1.rar")
            XCTAssertThrowsError(try ArchiveRunner.run(.init(operation:.extractRAR,inputs:[src],destination:temp.appendingPathComponent("result-"+folder)))) {XCTAssertEqual($0 as? ArchiveFailure,.missingVolume)}
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:temp.path),[])
        }
    }

}
