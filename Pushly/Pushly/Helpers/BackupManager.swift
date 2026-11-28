import Foundation
import SwiftData
import UniformTypeIdentifiers
import SwiftUI

struct PushlyBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .zip] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum BackupManager {
    private static let currentVersion = 1

    struct Backup: Codable {
        var version: Int
        var exportedAt: Date
        var categories: [CategoryRecord]
        var events: [EventRecord]
    }

    struct CategoryRecord: Codable {
        var id: UUID
        var name: String
        var hexColor: String
        var createdAt: Date
        var sortOrder: Int
        var isHidden: Bool
    }

    struct EventRecord: Codable {
        var id: UUID
        var name: String
        var scheduledDate: Date
        var memo: String
        var urlString: String
        var amount: Decimal?
        var statusRaw: String
        var completedAt: Date?
        var notifyHour: Int
        var notifyMinute: Int
        var reminderIntervalMonths: Int?
        var lastCompletedDate: Date?
        var recurringIntervalMonths: Int?
        var recurringAnchorDay: Int?
        var recurringSourceID: UUID?
        // 以前のバージョンで書き出したファイルには無い項目なので Optional にする
        var recurringWeekdaysRaw: Int?
        var weeklyKeepsHistory: Bool?
        var seriesID: UUID?
        var elapsedNotificationFireDate: Date?
        var imageData: Data?
        var imageData2: Data?
        var imageData3: Data?
        var imageData4: Data?
        var imageData5: Data?
        var imageDataPath: String?
        var imageData2Path: String?
        var imageData3Path: String?
        var imageData4Path: String?
        var imageData5Path: String?
        var categoryID: UUID?
        var notificationRules: [NotificationRuleRecord]
    }

    struct NotificationRuleRecord: Codable {
        var id: UUID
        var timingRaw: String
        var customDaysBefore: Int?
        var message: String
        var isEnabled: Bool
    }

    @MainActor
    static func exportData(context: ModelContext) throws -> Data {
        try makeBackup(context: context, externalizeImages: false).manifestData
    }

    @MainActor
    static func exportArchiveData(context: ModelContext) throws -> Data {
        let payload = try makeBackup(context: context, externalizeImages: true)
        var files = payload.imageFiles
        files["manifest.json"] = payload.manifestData
        return try ZipStoreArchive.makeArchive(files: files)
    }

    @MainActor
    private static func makeBackup(
        context: ModelContext,
        externalizeImages: Bool
    ) throws -> (manifestData: Data, imageFiles: [String: Data]) {
        var imageFiles: [String: Data] = [:]

        let categories = try context.fetch(FetchDescriptor<Category>())
            .map { category in
                CategoryRecord(
                    id: category.id,
                    name: category.name,
                    hexColor: category.hexColor,
                    createdAt: category.createdAt,
                    sortOrder: category.sortOrder,
                    isHidden: category.isHidden
                )
            }

        let events = try context.fetch(FetchDescriptor<Event>())
            .map { event in
                func externalImage(_ data: Data?, slot: Int) -> (data: Data?, path: String?) {
                    guard let data else { return (nil, nil) }
                    guard externalizeImages else { return (data, nil) }
                    let path = "images/\(event.id.uuidString)-\(slot).bin"
                    imageFiles[path] = data
                    return (nil, path)
                }

                let image1 = externalImage(event.imageData, slot: 1)
                let image2 = externalImage(event.imageData2, slot: 2)
                let image3 = externalImage(event.imageData3, slot: 3)
                let image4 = externalImage(event.imageData4, slot: 4)
                let image5 = externalImage(event.imageData5, slot: 5)

                return EventRecord(
                    id: event.id,
                    name: event.name,
                    scheduledDate: event.scheduledDate,
                    memo: event.memo,
                    urlString: event.urlString,
                    amount: event.amount,
                    statusRaw: event.statusRaw,
                    completedAt: event.completedAt,
                    notifyHour: event.notifyHour,
                    notifyMinute: event.notifyMinute,
                    reminderIntervalMonths: event.reminderIntervalMonths,
                    lastCompletedDate: event.lastCompletedDate,
                    recurringIntervalMonths: event.recurringIntervalMonths,
                    recurringAnchorDay: event.recurringAnchorDay,
                    recurringSourceID: event.recurringSourceID,
                    recurringWeekdaysRaw: event.recurringWeekdaysRaw,
                    weeklyKeepsHistory: event.weeklyKeepsHistory,
                    seriesID: event.seriesID,
                    elapsedNotificationFireDate: event.elapsedNotificationFireDate,
                    imageData: image1.data,
                    imageData2: image2.data,
                    imageData3: image3.data,
                    imageData4: image4.data,
                    imageData5: image5.data,
                    imageDataPath: image1.path,
                    imageData2Path: image2.path,
                    imageData3Path: image3.path,
                    imageData4Path: image4.path,
                    imageData5Path: image5.path,
                    categoryID: event.category?.id,
                    notificationRules: (event.notificationRules ?? []).map { rule in
                        NotificationRuleRecord(
                            id: rule.id,
                            timingRaw: rule.timingRaw,
                            customDaysBefore: rule.customDaysBefore,
                            message: rule.message,
                            isEnabled: rule.isEnabled
                        )
                    }
                )
            }

        let backup = Backup(
            version: currentVersion,
            exportedAt: .now,
            categories: categories,
            events: events
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try encoder.encode(backup), imageFiles)
    }

    @MainActor
    static func importData(_ data: Data, context: ModelContext) throws {
        if let files = try? ZipStoreArchive.readArchive(data),
           let manifest = files["manifest.json"] {
            try importManifestData(manifest, imageFiles: files, context: context)
            return
        }

        try importManifestData(data, imageFiles: [:], context: context)
    }

    @MainActor
    private static func importManifestData(
        _ data: Data,
        imageFiles: [String: Data],
        context: ModelContext
    ) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Backup.self, from: data)

        try eraseExistingData(context: context)

        var categoryMap: [UUID: Category] = [:]
        for record in backup.categories {
            let category = Category(name: record.name, hexColor: record.hexColor, sortOrder: record.sortOrder)
            category.id = record.id
            category.createdAt = record.createdAt
            category.isHidden = record.isHidden
            context.insert(category)
            categoryMap[record.id] = category
        }

        for record in backup.events {
            let event = Event(
                name: record.name,
                category: record.categoryID.flatMap { categoryMap[$0] },
                scheduledDate: record.scheduledDate
            )
            event.id = record.id
            event.memo = record.memo
            event.urlString = record.urlString
            event.amount = record.amount
            event.statusRaw = record.statusRaw
            event.completedAt = record.completedAt
            event.notifyHour = record.notifyHour
            event.notifyMinute = record.notifyMinute
            event.reminderIntervalMonths = record.reminderIntervalMonths
            event.lastCompletedDate = record.lastCompletedDate
            event.recurringIntervalMonths = record.recurringIntervalMonths
            event.recurringAnchorDay = record.recurringAnchorDay
            event.recurringSourceID = record.recurringSourceID
            event.recurringWeekdaysRaw = record.recurringWeekdaysRaw
            event.weeklyKeepsHistory = record.weeklyKeepsHistory ?? false
            event.seriesID = record.seriesID
            event.elapsedNotificationFireDate = record.elapsedNotificationFireDate
            event.imageData = record.imageData ?? record.imageDataPath.flatMap { imageFiles[$0] }
            event.imageData2 = record.imageData2 ?? record.imageData2Path.flatMap { imageFiles[$0] }
            event.imageData3 = record.imageData3 ?? record.imageData3Path.flatMap { imageFiles[$0] }
            event.imageData4 = record.imageData4 ?? record.imageData4Path.flatMap { imageFiles[$0] }
            event.imageData5 = record.imageData5 ?? record.imageData5Path.flatMap { imageFiles[$0] }
            context.insert(event)

            for ruleRecord in record.notificationRules {
                let rule = NotificationRule(
                    timing: NotificationTiming(rawValue: ruleRecord.timingRaw) ?? .dayBefore,
                    message: ruleRecord.message,
                    customDaysBefore: ruleRecord.customDaysBefore
                )
                rule.id = ruleRecord.id
                rule.timingRaw = ruleRecord.timingRaw
                rule.isEnabled = ruleRecord.isEnabled
                rule.event = event
                context.insert(rule)
            }
        }

        try context.save()
        WidgetDataWriter.updateSnapshot(context: context)
        Task { await NotificationPlanner.rebuild(context: context) }
    }

    @MainActor
    private static func eraseExistingData(context: ModelContext) throws {
        for rule in try context.fetch(FetchDescriptor<NotificationRule>()) {
            context.delete(rule)
        }
        for event in try context.fetch(FetchDescriptor<Event>()) {
            context.delete(event)
        }
        for category in try context.fetch(FetchDescriptor<Category>()) {
            context.delete(category)
        }
        for template in try context.fetch(FetchDescriptor<Template>()) {
            context.delete(template)
        }
        try context.save()
    }
}

private enum ZipStoreArchive {
    private struct Entry {
        let name: String
        let data: Data
        let crc: UInt32
        let localHeaderOffset: UInt32
    }

    static func makeArchive(files: [String: Data]) throws -> Data {
        var archive = Data()
        var entries: [Entry] = []

        for name in files.keys.sorted() {
            guard let fileData = files[name],
                  let nameData = name.data(using: .utf8) else { continue }
            let crc = CRC32.checksum(fileData)
            let offset = UInt32(archive.count)

            archive.appendUInt32LE(0x04034b50)
            archive.appendUInt16LE(20)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt32LE(crc)
            archive.appendUInt32LE(UInt32(fileData.count))
            archive.appendUInt32LE(UInt32(fileData.count))
            archive.appendUInt16LE(UInt16(nameData.count))
            archive.appendUInt16LE(0)
            archive.append(nameData)
            archive.append(fileData)

            entries.append(Entry(name: name, data: fileData, crc: crc, localHeaderOffset: offset))
        }

        let centralDirectoryOffset = UInt32(archive.count)

        for entry in entries {
            guard let nameData = entry.name.data(using: .utf8) else { continue }
            archive.appendUInt32LE(0x02014b50)
            archive.appendUInt16LE(20)
            archive.appendUInt16LE(20)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt32LE(entry.crc)
            archive.appendUInt32LE(UInt32(entry.data.count))
            archive.appendUInt32LE(UInt32(entry.data.count))
            archive.appendUInt16LE(UInt16(nameData.count))
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt16LE(0)
            archive.appendUInt32LE(0)
            archive.appendUInt32LE(entry.localHeaderOffset)
            archive.append(nameData)
        }

        let centralDirectorySize = UInt32(archive.count) - centralDirectoryOffset

        archive.appendUInt32LE(0x06054b50)
        archive.appendUInt16LE(0)
        archive.appendUInt16LE(0)
        archive.appendUInt16LE(UInt16(entries.count))
        archive.appendUInt16LE(UInt16(entries.count))
        archive.appendUInt32LE(centralDirectorySize)
        archive.appendUInt32LE(centralDirectoryOffset)
        archive.appendUInt16LE(0)

        return archive
    }

    static func readArchive(_ data: Data) throws -> [String: Data] {
        var offset = 0
        var files: [String: Data] = [:]

        while offset + 30 <= data.count {
            let signature = data.uint32LE(at: offset)
            if signature == 0x02014b50 || signature == 0x06054b50 { break }
            guard signature == 0x04034b50 else {
                throw CocoaError(.fileReadCorruptFile)
            }

            let method = data.uint16LE(at: offset + 8)
            guard method == 0 else {
                throw CocoaError(.fileReadUnsupportedScheme)
            }

            let compressedSize = Int(data.uint32LE(at: offset + 18))
            let nameLength = Int(data.uint16LE(at: offset + 26))
            let extraLength = Int(data.uint16LE(at: offset + 28))
            let nameStart = offset + 30
            let nameEnd = nameStart + nameLength
            let fileStart = nameEnd + extraLength
            let fileEnd = fileStart + compressedSize

            guard nameEnd <= data.count, fileEnd <= data.count else {
                throw CocoaError(.fileReadCorruptFile)
            }

            let nameData = data.subdata(in: nameStart..<nameEnd)
            guard let name = String(data: nameData, encoding: .utf8) else {
                throw CocoaError(.fileReadCorruptFile)
            }

            files[name] = data.subdata(in: fileStart..<fileEnd)
            offset = fileEnd
        }

        return files
    }
}

private enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { value in
        var crc = UInt32(value)
        for _ in 0..<8 {
            if crc & 1 == 1 {
                crc = (crc >> 1) ^ 0xedb88320
            } else {
                crc >>= 1
            }
        }
        return crc
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            let index = Int((crc ^ UInt32(byte)) & 0xff)
            crc = (crc >> 8) ^ table[index]
        }
        return crc ^ 0xffffffff
    }
}

private extension Data {
    mutating func appendUInt16LE(_ value: UInt16) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 24) & 0xff))
    }

    func uint16LE(at offset: Int) -> UInt16 {
        UInt16(self[offset])
            | (UInt16(self[offset + 1]) << 8)
    }

    func uint32LE(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }
}
