import XCTest
@testable import CrossZipCore
final class PathPolicyTests: XCTestCase {
    func testRejectsTraversalAndAbsolutePaths() {
        for name in ["../evil", "/tmp/evil", "a/../evil", "C:/evil", "a\\evil", "a//b", "./x", "a/\0b"] {
            XCTAssertThrowsError(try PathPolicy.validate([EntryPath(name)], windows: false), name)
        }
    }
    func testRejectsWindowsDeviceNamesAndIllegalComponents() {
        for name in ["CON.txt", "aux", "COM1.log", "LPT9", "a/name.", "name ", "a:b", "a?b", "NUL.txt", "COM¹.txt"] {
            XCTAssertThrowsError(try PathPolicy.validate([EntryPath(name)], windows: true), name)
        }
    }
    func testDetectsCaseAndCanonicalUnicodeCollisions() {
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("A.txt"), EntryPath("a.txt")], windows: true))
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("é.txt"), EntryPath("e\u{301}.txt")], windows: false))
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("Folder/a"), EntryPath("folder/b")], windows: true))
    }
    func testDetectsFileAncestorAndDuplicateConflicts() {
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("a/b"), EntryPath("a")], windows: true))
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("a"), EntryPath("a/b")], windows: true))
        XCTAssertThrowsError(try PathPolicy.validate([EntryPath("a"), EntryPath("a")], windows: true))
    }
    func testAcceptsUnicodeAndImplicitParentDirectory() throws {
        try PathPolicy.validate([EntryPath("文档/", directory: true), EntryPath("文档/你好😀.txt"), EntryPath("empty/", directory: true)], windows: true)
    }
}
