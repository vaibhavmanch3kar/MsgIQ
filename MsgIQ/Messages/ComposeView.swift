import SwiftUI
import SwiftData
import MessageUI
import ContactsUI
import PhotosUI
import MsgIQCore

struct ComposeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    let seed: ComposeSeed

    @State private var recipients = ""
    @State private var text = ""
    @State private var addSignature = true
    @State private var photos: [PhotosPickerItem] = []
    @State private var attachments: [Data] = []
    @State private var showContacts = false
    @State private var showSystemSheet = false
    @State private var showLater = false
    @State private var sendAt = Date().addingTimeInterval(3600)
    @State private var line = 0
    @State private var problem: String?
    @State private var sending = false
    @FocusState private var bodyFocused: Bool

    private var numbers: [String] {
        recipients.split(whereSeparator: { ",;\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var finalBody: String {
        let sig = settings.signature.trimmingCharacters(in: .whitespacesAndNewlines)
        return (addSignature && !sig.isEmpty) ? text + "\n" + sig : text
    }
    private var canSendHere: Bool { MFMessageComposeViewController.canSendText() }
    private var lines: [CarrierBridge.Line] { model.mode == .fullCarrier ? CarrierBridge.lines() : [] }

    /// A rough guide to how many SMS parts the text will use.
    private var parts: (count: Int, left: Int) {
        let unicode = finalBody.unicodeScalars.contains { $0.value > 127 }
        let single = unicode ? 70 : 160, multi = unicode ? 67 : 153
        let length = finalBody.utf16.count
        if length <= single { return (length == 0 ? 0 : 1, single - length) }
        let count = Int((Double(length) / Double(multi)).rounded(.up))
        return (count, count * multi - length)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Phone numbers, separated by commas", text: $recipients)
                            .keyboardType(.numbersAndPunctuation)
                            .textContentType(.telephoneNumber)
                            .accessibilityIdentifier("compose-recipients")
                        Button { showContacts = true } label: { Image(systemName: "person.crop.circle.badge.plus").font(.title3) }
                            .accessibilityLabel("Choose from contacts")
                    }
                } header: {
                    Text("To").foregroundStyle(Theme.subtle)
                } footer: {
                    if numbers.count > 1 { Text("\(numbers.count) recipients. The message goes to each of them as your iPhone's group setting decides.") }
                }
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .focused($bodyFocused)
                        .accessibilityLabel("Message")
                        .accessibilityIdentifier("compose-body")
                    if settings.showQuickReplies {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(settings.quickReplies, id: \.self) { reply in
                                    Button(reply) { text = text.isEmpty ? reply : text + " " + reply }
                                        .font(.footnote)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Theme.accent.opacity(0.12), in: Capsule())
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    if !settings.signature.trimmingCharacters(in: .whitespaces).isEmpty {
                        Toggle("Add my signature", isOn: $addSignature)
                    }
                } header: {
                    Text("Message").foregroundStyle(Theme.subtle)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if parts.count > 0 { Text("About \(parts.count) SMS part\(parts.count == 1 ? "" : "s"), \(parts.left) characters left in this part.") }
                        Text("To dictate, tap the microphone on the keyboard.")
                    }
                }
                Section {
                    PhotosPicker(selection: $photos, maxSelectionCount: 5, matching: .images) {
                        Label(attachments.isEmpty ? "Add photos" : "\(attachments.count) photo\(attachments.count == 1 ? "" : "s") attached", systemImage: "photo.on.rectangle.angled")
                    }
                    if !attachments.isEmpty {
                        Button("Remove photos", role: .destructive) {
                            attachments = []
                            photos = []
                        }
                    }
                } footer: {
                    Text("Photos are sent as MMS or iMessage by your iPhone, if your plan allows it.").foregroundStyle(Theme.subtle)
                }
                if lines.count > 1 {
                    Section(header: SectionHeaderText("Send from")) {
                        Picker("Line", selection: $line) {
                            ForEach(lines) { Text($0.label).tag($0.id) }
                        }
                    }
                }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger) }
                }
                Section {
                    Button { send() } label: {
                        Label(model.mode == .fullCarrier ? "Send" : "Continue to send", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(numbers.isEmpty || finalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("compose-send")
                    Button { showLater = true } label: { Label("Remind me to send it later", systemImage: "clock") }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button { saveDraft(sendAt: nil); dismiss() } label: { Label("Save as draft", systemImage: "doc.text") }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && recipients.isEmpty)
                        .accessibilityIdentifier("compose-draft")
                } footer: {
                    Text(model.mode == .fullCarrier
                         ? "MsgIQ sends this through your carrier."
                         : "Apple's own message sheet opens next, and you press Send there. iOS does not let an app send a text by itself, so a later time works as a reminder.")
                }
            }
            .navigationTitle(L("New message"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() }.accessibilityIdentifier("compose-cancel") }
            }
            .onAppear {
                recipients = seed.recipients
                text = seed.body
                if seed.recipients.isEmpty == false && seed.body.isEmpty { bodyFocused = true }
            }
            .onChange(of: photos) { _, items in
                Task {
                    var loaded: [Data] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self) { loaded.append(data) }
                    }
                    attachments = loaded
                }
            }
            .sheet(isPresented: $showContacts) {
                ContactPicker { number in
                    recipients = recipients.trimmingCharacters(in: .whitespaces).isEmpty ? number : recipients + ", " + number
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showSystemSheet) {
                SystemMessageSheet(recipients: numbers, body: finalBody, attachments: attachments) { result in
                    showSystemSheet = false
                    if result == .sent {
                        recordSent()
                        dismiss()
                    } else if result == .failed {
                        problem = "The message was not sent."
                    }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showLater) { laterSheet }
        }
    }

    private var laterSheet: some View {
        NavigationStack {
            Form {
                DatePicker("Remind me at", selection: $sendAt, in: Date().addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                Text("At that time MsgIQ sends you a notification. Tapping it opens this message, ready to send.")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
            }
            .navigationTitle("Send later")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { showLater = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Save")) {
                        let id = saveDraft(sendAt: sendAt)
                        let to = recipients
                        let at = sendAt
                        Task {
                            _ = await Notifier.requestPermission()
                            await Notifier.scheduleDraft(id: id, recipients: to, at: at)
                        }
                        showLater = false
                        model.say("Saved. MsgIQ will remind you.")
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    @discardableResult
    private func saveDraft(sendAt: Date?) -> String {
        let id = seed.draftID
        var existing: DraftRecord?
        if let id {
            var d = FetchDescriptor<DraftRecord>(predicate: #Predicate { $0.id == id })
            d.fetchLimit = 1
            existing = try? ctx.fetch(d).first
        }
        let draft = existing ?? DraftRecord(recipients: recipients, body: text)
        draft.recipients = recipients
        draft.body = text
        draft.updated = Date()
        draft.sendAt = sendAt
        if existing == nil { ctx.insert(draft) }
        try? ctx.save()
        return draft.id
    }

    private func send() {
        problem = nil
        if model.mode == .fullCarrier {
            sending = true
            let targets = numbers
            let body = finalBody
            let chosen = line
            Task {
                do {
                    for number in targets { try await CarrierBridge.sendSMS(to: number, body: body, line: chosen) }
                    recordSent()
                    dismiss()
                } catch {
                    problem = error.localizedDescription
                }
                sending = false
            }
        } else if canSendHere {
            showSystemSheet = true
        } else {
            problem = "This device cannot send text messages. On an iPhone with a SIM, Apple's message sheet opens here."
        }
    }

    /// Keeps a copy of what was sent through MsgIQ, and clears the draft.
    private func recordSent() {
        let now = Date()
        let sent = numbers.map { IncomingMessage(sender: $0, body: finalBody, date: now, direction: .outgoing) }
        if let id = seed.draftID {
            Notifier.cancelDraft(id: id)
            try? ctx.delete(model: DraftRecord.self, where: #Predicate { $0.id == id })
            try? ctx.save()
        }
        Haptics.success()
        Task { await model.importMessages(sent, source: "sent") }
    }
}

/// Apple's own send sheet. The user reviews the message and presses Send there.
struct SystemMessageSheet: UIViewControllerRepresentable {
    let recipients: [String]
    let body: String
    let attachments: [Data]
    let done: (MessageComposeResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.messageComposeDelegate = context.coordinator
        controller.recipients = recipients
        controller.body = body
        if MFMessageComposeViewController.canSendAttachments() {
            for (i, data) in attachments.enumerated() {
                controller.addAttachmentData(data, typeIdentifier: "public.jpeg", filename: "photo-\(i + 1).jpg")
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let done: (MessageComposeResult) -> Void
        init(done: @escaping (MessageComposeResult) -> Void) { self.done = done }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            done(result)
        }
    }
}

/// The system contact picker. It hands back only the number the user taps;
/// MsgIQ never asks for access to the whole address book.
struct ContactPicker: UIViewControllerRepresentable {
    let picked: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(picked: picked) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        return picker
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let picked: (String) -> Void
        init(picked: @escaping (String) -> Void) { self.picked = picked }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            if let number = contact.phoneNumbers.first?.value.stringValue { picked(number) }
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            if let number = (contactProperty.value as? CNPhoneNumber)?.stringValue { picked(number) }
        }
    }
}
