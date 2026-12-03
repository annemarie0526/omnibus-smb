import Foundation
import SwiftData

// Contacts and distribution lists (M2 step 2, brief F-006, F-009). Follows the CloudKit schema rules in Models.swift.

/// Anyone on the production: cast, crew, design, or production staff (Decision 27).
/// The brief calls this `CastMember`; it covers everyone, so it's named `Contact`.
@Model final class Contact {
    var name: String = ""
    /// Raw value of `ContactCategory`.
    var categoryRaw: String = ContactCategory.cast.rawValue
    /// The character for cast ("Irina"); the position for everyone else ("Sound Operator", "Director").
    var role: String = ""
    var phone: String = ""
    var email: String = ""
    var emergencyContactName: String = ""
    var emergencyContactPhone: String = ""
    /// Raw value of `Honorific` ("Ms."), used on Daily Calls (Decision 48).
    var honorificRaw: String = ""
    var show: Show?

    /// Kept in its own record so the sensitive field has its own access path (brief §10, Decision 28).
    /// Never included in reports or exports.
    @Relationship(deleteRule: .cascade, inverse: \MedicalNote.contact) var medicalNote: MedicalNote?
    /// Removing a contact removes them from every distribution list.
    @Relationship(deleteRule: .cascade, inverse: \Recipient.contact) var recipients: [Recipient]? = []
    /// Shows whose reports end with this person's contact details. Deleting the contact just clears it.
    @Relationship(deleteRule: .nullify, inverse: \Show.reportContact) var reportContactFor: [Show]? = []
    /// Characters this actor plays. Deleting the contact leaves the characters, uncast.
    @Relationship(deleteRule: .nullify, inverse: \ShowCharacter.actor) var characters: [ShowCharacter]? = []
    /// Crew calls this contact is on. Deleting the contact removes them from those calls.
    @Relationship(deleteRule: .cascade, inverse: \CallEntry.contact) var callEntries: [CallEntry]? = []

    var category: ContactCategory {
        get { ContactCategory(rawValue: categoryRaw) ?? .production }
        set { categoryRaw = newValue.rawValue }
    }

    init(name: String, category: ContactCategory = .cast) {
        self.name = name
        self.categoryRaw = category.rawValue
    }
}

/// Raw values are persisted — never change them.
nonisolated enum ContactCategory: String, CaseIterable, Identifiable, Sendable {
    case cast, crew, design, production

    var id: Self { self }
    var name: String {
        switch self {
        case .cast: "Cast"
        case .crew: "Crew"
        case .design: "Design"
        case .production: "Production"
        }
    }
    /// What `Contact.role` means for this category.
    var roleLabel: String { self == .cast ? "Character" : "Position" }
}

/// A contact's medical and allergy notes. PSM-only; hidden until asked for (Decision 28).
@Model final class MedicalNote {
    var text: String = ""
    var contact: Contact?

    init(text: String = "") { self.text = text }
}

/// A named group of people a report is emailed to, e.g. "Full Company" (F-009).
@Model final class DistributionList {
    var name: String = ""
    var show: Show?
    @Relationship(deleteRule: .cascade, inverse: \Recipient.list) var recipients: [Recipient]? = []

    init(name: String) { self.name = name }

    /// Email addresses for the To line, in the order shown in the list.
    var toAddresses: [String] { addresses(cc: false) }
    /// Email addresses for the Cc line. An address already on the To line isn't repeated.
    var ccAddresses: [String] {
        let to = Set(toAddresses.map { $0.lowercased() })
        return addresses(cc: true).filter { !to.contains($0.lowercased()) }
    }

    /// Recipients sorted for display: To before Cc, then by name.
    var sortedRecipients: [Recipient] {
        (recipients ?? []).sorted { ($0.isCc ? 1 : 0, $0.displayName) < ($1.isCc ? 1 : 0, $1.displayName) }
    }

    private func addresses(cc: Bool) -> [String] {
        var seen = Set<String>()
        return sortedRecipients.filter { $0.isCc == cc }.compactMap(\.address)
            .filter { seen.insert($0.lowercased()).inserted }
    }

    /// Adds contacts who aren't on the list yet.
    func add(_ contacts: [Contact], cc: Bool, in context: ModelContext) {
        let existing = Set((recipients ?? []).compactMap(\.contact?.persistentModelID))
        for contact in contacts where !existing.contains(contact.persistentModelID) {
            let recipient = Recipient(contact: contact, isCc: cc)
            context.insert(recipient)
            recipient.list = self
        }
    }
}

/// One person on a distribution list: a contact (whose current email is used) or an extra address.
@Model final class Recipient {
    var contact: Contact?
    /// Used only for extra addresses that aren't contacts.
    var email: String = ""
    /// Decision 36: each person is either To or Cc.
    var isCc: Bool = false
    var list: DistributionList?

    init(contact: Contact? = nil, email: String = "", isCc: Bool = false) {
        self.contact = contact
        self.email = email
        self.isCc = isCc
    }

    /// The address to send to, or `nil` if there isn't one (e.g. a contact with no email yet).
    var address: String? {
        let value = (contact?.email ?? email).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    var displayName: String { contact?.name ?? email }

    /// A light check for typing mistakes ("name@domain.tld"); Mail does the real validation.
    static func looksLikeEmail(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !trimmed.contains(" ") else { return false }
        let domain = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        return domain.count >= 2 && !domain.contains { $0.isEmpty }
    }
}

extension Show {
    /// Contacts in a category, by name.
    func contacts(in category: ContactCategory) -> [Contact] {
        (contacts ?? []).filter { $0.category == category }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var sortedDistributionLists: [DistributionList] {
        (distributionLists ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
