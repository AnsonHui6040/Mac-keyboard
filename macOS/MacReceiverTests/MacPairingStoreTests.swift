import CryptoKit
import RemoteKeyboardCore
import Security
import XCTest
@testable import MacReceiver

final class MacPairingStoreTests: XCTestCase {
    private var root: URL!
    private var directory: URL!
    private var keychainService = ""
    private var store: MacPairingStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        directory = root.appendingPathComponent("RemoteKeyboardReceiver")
        keychainService = "com.ansonhui.remotekeyboard.pairing.test.\(UUID().uuidString)"
        store = makeStore()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        for account in ["pairKey", "pairKey.v2"] {
            SecItemDelete(keychainQuery(account: account) as CFDictionary)
        }
    }

    private func makeStore(directory: URL? = nil) -> MacPairingStore {
        MacPairingStore(directory: directory ?? self.directory, legacyKeychainService: keychainService)
    }

    private var phonesDirectory: URL { directory.appendingPathComponent("phones") }
    private var hostFile: URL { directory.appendingPathComponent("host.json") }
    private var legacyFile: URL { directory.appendingPathComponent("pair-key") }

    private func keyFile(_ phone: PhoneIdentity) -> URL {
        phonesDirectory.appendingPathComponent(phone.id.map { String(format: "%02x", $0) }.joined() + ".key")
    }

    private func infoFile(_ phone: PhoneIdentity) -> URL {
        phonesDirectory.appendingPathComponent(phone.id.map { String(format: "%02x", $0) }.joined() + ".json")
    }

    private func keychainQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
    }

    private func bytes(_ key: SymmetricKey?) -> Data? { key?.withUnsafeBytes { Data($0) } }

    private func permissions(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try XCTUnwrap(attributes[.posixPermissions] as? Int)
    }

    private func phone(_ n: UInt8, key: SymmetricKey = SymmetricKey(size: .bits256)) -> PairedPhone {
        PairedPhone(identity: TestIdentity.phone(n), pairKey: key)
    }

    /// The user-immutable flag: renaming over the file and unlinking it fail with EPERM, reading it still works.
    private func setImmutable(_ url: URL, _ immutable: Bool) {
        XCTAssertEqual(chflags(url.path, immutable ? UInt32(UF_IMMUTABLE) : 0), 0)
    }

    private func dotFiles(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".") }
    }

    // MARK: Host identity

    func testHostIdentityIsStableAcrossLoads() throws {
        let first = store.loadHost()
        XCTAssertEqual(first.id.count, 16)
        XCTAssertEqual(first.name, "Mac", "a new host.json is named after the platform, not the computer")
        XCTAssertEqual(first.platform, .mac)
        XCTAssertEqual(store.loadHost(), first, "the same object answers again")
        XCTAssertEqual(makeStore().loadHost(), first, "and so does a new launch: read back from host.json")
    }

    func testExistingHostFileKeepsItsStoredName() throws {
        let stored = HostIdentity(id: Data(repeating: 5, count: 16), name: "書房的 MacBook", platform: .mac)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(stored).write(to: hostFile)
        XCTAssertEqual(makeStore().loadHost(), stored, "an existing host.json is never renamed automatically")
    }

    // MARK: Rename

    func testRenamePersistsAcrossANewStoreAndKeepsTheId() throws {
        let first = store.loadHost()
        let renamed = try store.renameHost("  書房  \n")
        XCTAssertEqual(renamed.name, "書房", "whitespace and newlines around the name are trimmed")
        XCTAssertEqual(renamed.id, first.id)
        XCTAssertEqual(renamed.platform, first.platform)
        XCTAssertEqual(store.loadHost(), renamed, "the cache is updated")
        XCTAssertEqual(makeStore().loadHost(), renamed, "and host.json holds it")
        XCTAssertEqual(try permissions(hostFile), 0o600)
    }

    func testRenameClampsToThirtyTwoBytesOnAScalarBoundary() throws {
        let renamed = try store.renameHost(String(repeating: "測", count: 11))
        XCTAssertEqual(renamed.name, String(repeating: "測", count: 10))
        XCTAssertTrue(renamed.isValid)
        XCTAssertEqual(makeStore().loadHost().name, String(repeating: "測", count: 10))
    }

    func testRenameToNothingFallsBackToMac() throws {
        _ = try store.renameHost("書房")
        XCTAssertEqual(try store.renameHost("   \n ").name, "Mac")
        XCTAssertEqual(makeStore().loadHost().name, "Mac")
    }

    func testRenameLeavesThePhonesAlone() throws {
        try store.save(phone(1))
        try store.save(phone(2))
        _ = try store.renameHost("客廳")
        XCTAssertEqual(makeStore().loadPhones().map(\.identity), [TestIdentity.phone(1), TestIdentity.phone(2)])
    }

    func testUnreadableHostFileIsReplacedByANewIdentity() throws {
        let first = store.loadHost()
        try Data("not json".utf8).write(to: hostFile)
        let again = makeStore().loadHost()
        XCTAssertNotEqual(again.id, first.id, "a damaged host.json is a new host")
        XCTAssertTrue(again.isValid)
        XCTAssertEqual(makeStore().loadHost(), again, "and the new one is stored")
    }

    func testMissingHostFileMakesANewIdentityAndKeepsThePhones() throws {
        try store.save(phone(1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: hostFile.path))
        let host = makeStore().loadHost()
        XCTAssertTrue(host.isValid)
        XCTAssertEqual(makeStore().loadPhones().count, 1, "a missing file is a first run, not damage")
        XCTAssertEqual(makeStore().loadHost(), host)
    }

    func testDamagedHostFileMakesANewIdentityAndClearsThePhones() throws {
        let first = store.loadHost()
        try store.save(phone(1))
        try store.save(phone(2))
        try Data("not json".utf8).write(to: hostFile)
        let fresh = makeStore()
        let again = fresh.loadHost()
        XCTAssertNotEqual(again.id, first.id)
        XCTAssertEqual(fresh.loadPhones(), [], "phones paired with the old identity can never connect again")
        XCTAssertEqual(makeStore().loadPhones(), [])
        XCTAssertEqual(makeStore().loadHost(), again)
    }

    func testSymlinkHostFileMakesANewIdentityAndClearsThePhones() throws {
        let first = store.loadHost()
        try store.save(phone(1))
        let target = root.appendingPathComponent("elsewhere.json")
        try FileManager.default.moveItem(at: hostFile, to: target)
        try FileManager.default.createSymbolicLink(at: hostFile, withDestinationURL: target)
        let fresh = makeStore()
        XCTAssertNotEqual(fresh.loadHost().id, first.id)
        XCTAssertEqual(fresh.loadPhones(), [])
    }

    func testIntactHostFileLeavesThePhonesAlone() throws {
        let host = store.loadHost()
        try store.save(phone(1))
        let fresh = makeStore()
        XCTAssertEqual(fresh.loadHost(), host)
        XCTAssertEqual(fresh.loadPhones().count, 1)
    }

    // MARK: Phones

    func testSecondPhoneDoesNotReplaceFirst() throws {
        let first = phone(1), second = phone(2)
        try store.save(first)
        try store.save(second)
        let loaded = store.loadPhones()
        XCTAssertEqual(loaded.map(\.identity), [first.identity, second.identity], "kept in the order they were added")
        XCTAssertEqual(bytes(loaded[0].pairKey), bytes(first.pairKey))
        XCTAssertEqual(bytes(loaded[1].pairKey), bytes(second.pairKey))
    }

    func testAddedDatesAreReadBackAndSurviveAnOverwrite() throws {
        let before = Date()
        try store.save(phone(1))
        let first = try XCTUnwrap(store.loadAddedDates()[TestIdentity.phone(1).id])
        XCTAssertLessThan(abs(first.timeIntervalSince(before)), 5)
        try store.save(phone(1))
        XCTAssertEqual(store.loadAddedDates()[TestIdentity.phone(1).id], first, "an overwrite keeps the original date")
        XCTAssertNil(store.loadAddedDates()[TestIdentity.phone(2).id])
    }

    func testSamePhoneIdOverwrites() throws {
        let first = phone(1), other = phone(2)
        try store.save(first)
        try store.save(other)
        let renamed = PairedPhone(
            identity: PhoneIdentity(id: first.identity.id, name: "新名字", platform: .android), pairKey: SymmetricKey(size: .bits256))
        try store.save(renamed)
        let loaded = store.loadPhones()
        XCTAssertEqual(loaded.count, 2, "no third entry")
        XCTAssertEqual(loaded.first?.identity, renamed.identity, "the record is replaced and keeps its place")
        XCTAssertEqual(bytes(loaded.first?.pairKey), bytes(renamed.pairKey))
        XCTAssertNotEqual(bytes(loaded.first?.pairKey), bytes(first.pairKey))
    }

    func testNinthPhoneIsRefused() throws {
        for n in 1...8 { try store.save(phone(UInt8(n))) }
        XCTAssertThrowsError(try store.save(phone(9))) { XCTAssertEqual($0 as? PairingStoreError, .full) }
        XCTAssertEqual(store.loadPhones().count, 8)
        XCTAssertFalse(FileManager.default.fileExists(atPath: keyFile(TestIdentity.phone(9)).path), "nothing of the ninth was written")
        // A phone that is already there can still be paired again when eight are stored.
        XCTAssertNoThrow(try store.save(phone(3)))
        XCTAssertEqual(store.loadPhones().count, 8)
    }

    func testFilesAre0600() throws {
        let p = phone(1)
        try store.save(p)
        _ = store.loadHost()
        XCTAssertEqual(try permissions(keyFile(p.identity)), 0o600)
        XCTAssertEqual(try permissions(infoFile(p.identity)), 0o600)
        XCTAssertEqual(try permissions(hostFile), 0o600)
        XCTAssertEqual(try permissions(directory), 0o700)
        XCTAssertEqual(try permissions(phonesDirectory), 0o700)
        try store.save(p)
        XCTAssertEqual(try permissions(keyFile(p.identity)), 0o600, "replacing keeps the mode")
        XCTAssertEqual(try permissions(infoFile(p.identity)), 0o600)
    }

    func testLegacyKeyFileIsRemoved() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 32).write(to: legacyFile)
        let host = store.loadHost()
        store.removeLegacyKey()
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyFile.path))
        XCTAssertTrue(store.loadPhones().isEmpty, "the panel is back to unpaired")
        XCTAssertEqual(store.loadHost(), host, "removing the old key leaves the host alone")
        store.removeLegacyKey()
    }

    func testLegacyKeychainItemsAreRemovedToo() throws {
        for account in ["pairKey", "pairKey.v2"] {
            var item = keychainQuery(account: account)
            item[kSecValueData as String] = Data(repeating: 7, count: 32)
            XCTAssertEqual(SecItemAdd(item as CFDictionary, nil), errSecSuccess)
        }
        store.removeLegacyKey()
        for account in ["pairKey", "pairKey.v2"] {
            XCTAssertEqual(SecItemCopyMatching(keychainQuery(account: account) as CFDictionary, nil), errSecItemNotFound)
        }
    }

    func testDeleteRemovesBothFilesAndOnlyThatPhone() throws {
        let first = phone(1), second = phone(2)
        try store.save(first)
        try store.save(second)
        store.delete(phoneId: first.identity.id)
        XCTAssertEqual(store.loadPhones().map(\.identity), [second.identity])
        XCTAssertFalse(FileManager.default.fileExists(atPath: keyFile(first.identity).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: infoFile(first.identity).path))
        store.delete(phoneId: first.identity.id)
        store.delete(phoneId: Data(repeating: 1, count: 16))
        XCTAssertEqual(store.loadPhones().count, 1, "deleting what is not there is not an error")
    }

    func testAPhoneWithAWrongLengthKeyFileIsSkipped() throws {
        let p = phone(1)
        try store.save(p)
        for length in [0, 31, 33] {
            try Data(repeating: 1, count: length).write(to: keyFile(p.identity))
            XCTAssertTrue(store.loadPhones().isEmpty, "length \(length)")
        }
    }

    func testSymlinkInPlaceOfAKeyFileIsSkipped() throws {
        let p = phone(1)
        try store.save(p)
        let target = root.appendingPathComponent("elsewhere")
        try Data(repeating: 9, count: 32).write(to: target)
        try FileManager.default.removeItem(at: keyFile(p.identity))
        try FileManager.default.createSymbolicLink(at: keyFile(p.identity), withDestinationURL: target)
        XCTAssertTrue(store.loadPhones().isEmpty)
    }

    func testSaveReplacesASymlinkWithoutWritingThroughIt() throws {
        let p = phone(1)
        try store.save(p)
        let target = root.appendingPathComponent("elsewhere")
        let original = Data(repeating: 9, count: 32)
        try original.write(to: target)
        try FileManager.default.removeItem(at: keyFile(p.identity))
        try FileManager.default.createSymbolicLink(at: keyFile(p.identity), withDestinationURL: target)
        let again = PairedPhone(identity: p.identity, pairKey: SymmetricKey(size: .bits256))
        try store.save(again)
        XCTAssertEqual(try Data(contentsOf: target), original)
        XCTAssertEqual(bytes(store.loadPhones().first?.pairKey), bytes(again.pairKey))
    }

    func testAPhoneRecordWhoseIdDoesNotMatchItsFileNameIsSkipped() throws {
        let p = phone(1)
        try store.save(p)
        let other = TestIdentity.phone(2)
        let forged = try JSONEncoder().encode(other)
        try forged.write(to: infoFile(p.identity))
        XCTAssertTrue(store.loadPhones().isEmpty)
    }

    func testNoTemporaryFileLeftBehind() throws {
        let p = phone(1)
        try store.save(p)
        try store.save(p)
        _ = store.loadHost()
        let names = try FileManager.default.contentsOfDirectory(atPath: phonesDirectory.path).sorted()
        XCTAssertEqual(names.count, 2)
        XCTAssertTrue(names.allSatisfy { !$0.hasPrefix(".") })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), ["host.json", "phones"])
    }

    func testSaveThrowsWhenDirectoryCannotBeCreated() throws {
        let blocker = root.appendingPathComponent("blocker")
        try Data().write(to: blocker)
        let blocked = makeStore(directory: blocker.appendingPathComponent("sub"))
        XCTAssertThrowsError(try blocked.save(phone(1))) { error in
            guard case PairingStoreError.file = error else { return XCTFail("\(error)") }
        }
        XCTAssertTrue(blocked.loadPhones().isEmpty)
    }

    // MARK: Failed steps

    func testReplacingAPhoneWhoseRecordCannotBeWrittenKeepsTheOldKey() throws {
        let first = phone(1)
        try store.save(first)
        let again = PairedPhone(
            identity: PhoneIdentity(id: first.identity.id, name: "新名字", platform: .ios), pairKey: SymmetricKey(size: .bits256))
        setImmutable(infoFile(first.identity), true)
        defer { setImmutable(infoFile(first.identity), false) }
        XCTAssertThrowsError(try store.save(again))
        let loaded = makeStore().loadPhones()
        XCTAssertEqual(loaded.map(\.identity), [first.identity])
        XCTAssertEqual(bytes(loaded.first?.pairKey), bytes(first.pairKey))
        XCTAssertEqual(try dotFiles(in: phonesDirectory), [])
    }

    func testReplacingAPhoneWhoseKeyCannotBeReplacedKeepsTheOldKey() throws {
        let first = phone(1)
        try store.save(first)
        setImmutable(keyFile(first.identity), true)
        defer { setImmutable(keyFile(first.identity), false) }
        XCTAssertThrowsError(try store.save(phone(1)))
        let loaded = store.loadPhones()
        XCTAssertEqual(loaded.map(\.identity), [first.identity])
        XCTAssertEqual(bytes(loaded.first?.pairKey), bytes(first.pairKey))
        XCTAssertEqual(try dotFiles(in: phonesDirectory), [])
    }

    func testSavingWorksAgainOnceTheFileCanBeWritten() throws {
        let first = phone(1), again = phone(1)
        try store.save(first)
        setImmutable(infoFile(first.identity), true)
        defer { setImmutable(infoFile(first.identity), false) }
        XCTAssertThrowsError(try store.save(again))
        setImmutable(infoFile(first.identity), false)
        try store.save(again)
        XCTAssertEqual(bytes(store.loadPhones().first?.pairKey), bytes(again.pairKey))
        XCTAssertEqual(try dotFiles(in: phonesDirectory), [])
    }

    func testALeftoverKeyWithoutARecordIsReplaced() throws {
        let p = phone(1)
        try FileManager.default.createDirectory(at: phonesDirectory, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 32).write(to: keyFile(p.identity))
        try store.save(p)
        XCTAssertEqual(bytes(store.loadPhones().first?.pairKey), bytes(p.pairKey))
    }

    func testALeftoverKeyThatCannotBeRemovedStopsTheSaveBeforeAnyRecord() throws {
        let p = phone(1)
        try FileManager.default.createDirectory(at: phonesDirectory, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 32).write(to: keyFile(p.identity))
        setImmutable(keyFile(p.identity), true)
        defer { setImmutable(keyFile(p.identity), false) }
        XCTAssertThrowsError(try store.save(p)) { error in
            guard case PairingStoreError.file(let step) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(step.hasPrefix("remove leftover key"), step)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: infoFile(p.identity).path))
        XCTAssertEqual(try dotFiles(in: phonesDirectory), [])
    }

    func testALeftoverKeyIsRemovedEvenWhenTheRecordCannotBeWritten() throws {
        let p = phone(1)
        try FileManager.default.createDirectory(at: phonesDirectory, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 32).write(to: keyFile(p.identity))
        try Data("not json".utf8).write(to: infoFile(p.identity))
        setImmutable(infoFile(p.identity), true)
        defer { setImmutable(infoFile(p.identity), false) }
        XCTAssertThrowsError(try store.save(p))
        XCTAssertFalse(FileManager.default.fileExists(atPath: keyFile(p.identity).path), "a removed phone cannot come back")
        XCTAssertEqual(try dotFiles(in: phonesDirectory), [])
    }

    func testDeleteIsTrueWhenThePhoneIsGone() throws {
        let p = phone(1)
        try store.save(p)
        XCTAssertTrue(store.delete(phoneId: p.identity.id))
        XCTAssertTrue(store.delete(phoneId: p.identity.id), "a phone that is not there is gone")
        XCTAssertTrue(makeStore(directory: root.appendingPathComponent("never-made")).delete(phoneId: p.identity.id))
    }

    func testDeleteIsFalseWhenTheKeyStaysAndTheRecordIsStillRemoved() throws {
        let p = phone(1)
        try store.save(p)
        setImmutable(keyFile(p.identity), true)
        defer { setImmutable(keyFile(p.identity), false) }
        XCTAssertFalse(store.delete(phoneId: p.identity.id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keyFile(p.identity).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: infoFile(p.identity).path), "both files are tried")
        XCTAssertTrue(store.loadPhones().isEmpty, "a key without its record is not a phone")
    }

    func testDeleteIsFalseWhenOnlyTheRecordStays() throws {
        let p = phone(1)
        try store.save(p)
        setImmutable(infoFile(p.identity), true)
        defer { setImmutable(infoFile(p.identity), false) }
        XCTAssertFalse(store.delete(phoneId: p.identity.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: keyFile(p.identity).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: infoFile(p.identity).path))
    }

    // MARK: Staged files left by a crash

    func testANewStoreRemovesStagedFilesAndNothingElse() throws {
        let p = phone(1)
        try store.save(p)
        _ = store.loadHost()
        let stem = keyFile(p.identity).deletingPathExtension().lastPathComponent
        let staged = [
            phonesDirectory.appendingPathComponent(".\(stem).key.\(UUID().uuidString).tmp"),
            phonesDirectory.appendingPathComponent(".\(stem).json.\(UUID().uuidString).tmp"),
            directory.appendingPathComponent(".host.json.\(UUID().uuidString).tmp")
        ]
        let unrelated = [
            phonesDirectory.appendingPathComponent(".DS_Store"),
            phonesDirectory.appendingPathComponent(".\(stem).key.not-a-uuid.tmp"),
            phonesDirectory.appendingPathComponent(".notes.\(UUID().uuidString).tmp"),
            directory.appendingPathComponent(".DS_Store"),
            directory.appendingPathComponent(".other.json.\(UUID().uuidString).tmp")
        ]
        for file in staged + unrelated { try Data(repeating: 9, count: 32).write(to: file) }
        let fresh = makeStore()
        for file in staged { XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), file.lastPathComponent) }
        for file in unrelated { XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), file.lastPathComponent) }
        XCTAssertEqual(fresh.loadPhones().map(\.identity), [p.identity])
    }

    func testANewStoreDoesNotFollowASymlinkedPhonesDirectory() throws {
        let elsewhere = root.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staged = elsewhere.appendingPathComponent(".\(String(repeating: "a", count: 32)).key.\(UUID().uuidString).tmp")
        try Data(repeating: 9, count: 32).write(to: staged)
        try FileManager.default.createSymbolicLink(at: phonesDirectory, withDestinationURL: elsewhere)
        _ = makeStore()
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.path))
    }

    func testANewStoreLeavesASymlinkThatHasAStagedName() throws {
        try FileManager.default.createDirectory(at: phonesDirectory, withIntermediateDirectories: true)
        let target = root.appendingPathComponent("target")
        try Data(repeating: 9, count: 32).write(to: target)
        let link = phonesDirectory.appendingPathComponent(".\(String(repeating: "a", count: 32)).key.\(UUID().uuidString).tmp")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        _ = makeStore()
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), target.path)
    }

    func testANewStoreOnAMissingDirectoryCreatesNothing() {
        let missing = root.appendingPathComponent("never-made")
        _ = makeStore(directory: missing)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }
}
