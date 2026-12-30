import KursbulKit
import SwiftUI

// Mesajlar of the user side (web `docs/tabs/messages.md`, API doc 21). There is no push yet, so an open list asks again every
// 30 seconds and an open conversation every 10.

struct MessagesView: View {
    @Environment(\.openSearch) private var openSearch
    @Environment(AppModel.self) private var appModel
    @State private var rows: [ConversationResponse]?
    @State private var failed = false

    var body: some View {
        KursbulList {
            if let rows {
                ForEach(rows) { row in
                    NavigationLink { UserThreadView(conversation: row) } label: {
                        ConversationRowView(name: row.providerName ?? "", course: row.courseName, preview: ChatText.preview(row),
                                            date: row.lastMessageAt, unread: row.unreadCount, blocked: row.blockedByMe,
                                            color: kurumColor(row.providerId), logo: row.providerLogo?.urls?.small,
                                            time: row.lastMessageAt.map { DayText.short($0) })
                    }
                }
                if rows.isEmpty {
                    Text("messages.empty").foregroundStyle(KursbulColor.muted)
                    if let openSearch { FilledButton("apps.find", action: openSearch) }
                }
            } else if failed {
                Text("page.failed")
                Button("action.retry") { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .pageTitle("tab.messages")
        .refreshable { await load() }
        // Runs again when a conversation is closed, so its row is up to date at once.
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// The rows stay on screen while they are asked for again.
    private func load() async {
        let api = appModel.api
        do {
            let id = try await api.accountId()
            rows = try await everyPage { try await api.send(AccountChatEndpoints.list(accountId: id, page: $0, size: 100)) }
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

/// Opens a thread by id (from a notification or an application).
struct UserThreadScreen: View {
    let conversationId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = conversationId
        LoadingView(fetch: {
            let account = try await api.accountId()
            return try await api.send(AccountChatEndpoints.get(accountId: account, conversationId: id))
        }) { conversation, _ in
            UserThreadView(conversation: conversation)
        }
    }
}

struct UserThreadView: View {
    @State var conversation: ConversationResponse
    @Environment(AppModel.self) private var appModel
    @State private var messages: [ChatMessageResponse] = []
    @State private var hasOlder = false
    @State private var draft = ""
    @State private var runner = ActionRunner()
    @State private var loaded = false
    @State private var failed = false
    @State private var confirmBlock = false
    @State private var reportedProvider: UUID?
    @State private var reportedMessage: UUID?
    @State private var height: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ThreadLinks {
                if let provider = conversation.providerId { ThreadLink("chat.providerPage", symbol: "building.2") { PublicProviderPage(providerId: provider) } }
                if let course = conversation.courseId, let name = conversation.courseName { ThreadLink(verbatim: name, symbol: "book") { PublicCoursePage(courseId: course) } }
            }
            thread
            if conversation.canSend {
                ChatComposer(placeholder: "thread.placeholder", draft: $draft, limit: 2000, isBusy: runner.isBusy) { await send() }
            } else if conversation.blockedByMe {
                HStack {
                    Text("messages.blockedByMe").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    Spacer(minLength: KursbulSpacing.s2)
                    Button("thread.unblock") { Task { await unblock() } }
                        .font(KursbulFont.button)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .disabled(runner.isBusy)
                }
                .padding()
                .background(KursbulColor.surface)
            } else {
                Text("messages.cannotSend").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).padding()
            }
        }
        .background(KursbulColor.background)
        .navigationTitle(conversation.providerName ?? "")
        .navyBar()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !conversation.blockedByMe {
                        Button("messages.block", role: .destructive) { confirmBlock = true }
                    }
                    if let provider = conversation.providerId {
                        Button("report.action", role: .destructive) { reportedProvider = provider }
                    }
                } label: { Image(systemName: "ellipsis").accessibilityLabel(Text("messages.more")) }
            }
        }
        // Dialogs sit outside the menu: one inside it goes away with the menu and never opens.
        .confirmationDialog("messages.block.confirm", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("messages.block", role: .destructive) { Task { await block() } }
            Button("action.cancel", role: .cancel) {}
        }
        .reportSheet($reportedProvider, type: .provider)
        .reportSheet($reportedMessage, type: .message)
        .actionAlert(runner)
        .task {
            if !loaded { await loadLatest() }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { await loadNewer() }
            }
        }
    }

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: KursbulSpacing.s2) { // not lazy: a lazy stack guesses heights and opens above the last message
                    if hasOlder {
                        Button("messages.older") { Task { await loadOlder() } }
                            .font(KursbulFont.button)
                            .frame(minHeight: KursbulSpacing.tapTarget)
                    }
                    ForEach(DayGroup.groups(messages, date: \.createdAt)) { day in
                        Text(day.title).font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.muted)
                            .padding(.top, KursbulSpacing.s2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(day.items) { message in
                            UserMessageBubble(message: message) { reportedMessage = message.id }.id(message.id)
                        }
                    }
                    if failed, messages.isEmpty {
                        Text("page.failed").font(KursbulFont.body)
                        Button("action.retry") { Task { await loadLatest() } }
                    } else if !loaded {
                        ProgressView().padding()
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, KursbulSpacing.s2)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: messages.last?.id) { _, last in if let last { proxy.scrollTo(last, anchor: .bottom) } }
            // The keyboard came up: the last message stays in sight.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { now in
                if now < height, let last = messages.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                height = now
            }
        }
    }

    private func block() async {
        await runner.run {
            let id = try await appModel.api.accountId()
            conversation = try await appModel.api.send(AccountChatEndpoints.block(accountId: id, conversationId: conversation.id))
        }
    }

    private func unblock() async {
        await runner.run {
            let id = try await appModel.api.accountId()
            _ = try await appModel.api.send(AccountSettingsAPI.unblock(id, conversationId: conversation.id))
            conversation = try await appModel.api.send(AccountChatEndpoints.get(accountId: id, conversationId: conversation.id))
        }
    }

    private func loadLatest() async {
        let api = appModel.api
        failed = false
        do {
            let id = try await api.accountId()
            let page = try await api.send(AccountChatEndpoints.messages(accountId: id, conversationId: conversation.id, size: 30))
            messages = page.items ?? []
            hasOlder = page.hasMore
            loaded = true
            await markRead(id)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    /// Only what came after the last message; a failure waits for the next turn.
    private func loadNewer() async {
        guard loaded else { return await loadLatest() }
        guard let last = messages.last else { return await loadLatest() }
        guard let id = try? await appModel.api.accountId(),
              let page = try? await appModel.api.send(AccountChatEndpoints.messages(accountId: id, conversationId: conversation.id, after: last.id, size: 30))
        else { return }
        let new = add(page.items ?? [])
        if new.contains(where: { !$0.own }) { await markRead(id) }
    }

    /// A message that is already there (a sent one) is not added twice.
    @discardableResult private func add(_ incoming: [ChatMessageResponse]) -> [ChatMessageResponse] {
        let known = Set(messages.map(\.id))
        let new = incoming.filter { !known.contains($0.id) }
        if !new.isEmpty { messages += new }
        return new
    }

    private func markRead(_ account: UUID) async {
        _ = try? await appModel.api.send(AccountChatEndpoints.markRead(accountId: account, conversationId: conversation.id))
    }

    private func loadOlder() async {
        guard let first = messages.first, let id = try? await appModel.api.accountId(),
              let page = try? await appModel.api.send(AccountChatEndpoints.messages(accountId: id, conversationId: conversation.id, before: first.id, size: 30))
        else { return }
        let known = Set(messages.map(\.id))
        messages = (page.items ?? []).filter { !known.contains($0.id) } + messages
        hasOlder = page.hasMore
    }

    private func send() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        await runner.run {
            let id = try await appModel.api.accountId()
            let message = try await appModel.api.send(AccountChatEndpoints.send(
                accountId: id, conversationId: conversation.id, SendMessageRequest(body: body)))
            // Anything the kurum wrote in the meantime stands before it.
            await loadNewer()
            add([message])
            draft = ""
        }
    }
}

struct UserMessageBubble: View {
    let message: ChatMessageResponse
    /// Offered for the kurum's messages only; step lines cannot be reported (doc 21).
    let report: () -> Void

    var body: some View {
        if message.kind == .applicationEvent, let event = message.event {
            if let application = event.applicationId {
                NavigationLink { UserApplicationPage(applicationId: application) } label: { line(event) }.buttonStyle(.plain)
            } else {
                line(event)
            }
        } else {
            ChatBubble(text: message.body ?? "", own: message.own, sender: message.senderName, date: message.createdAt,
                       time: message.createdAt.map { DayText.clock($0) })
                .contextMenu {
                    if !message.own {
                        Button("report.message", systemImage: "exclamationmark.bubble", role: .destructive, action: report)
                    }
                }
                .accessibilityAction(named: Text("report.message")) { if !message.own { report() } }
        }
    }

    private func line(_ event: MessageEventResponse) -> some View {
        Text(ChatText.step(event))
            .multilineTextAlignment(.center)
            .font(KursbulFont.small)
            .foregroundStyle(KursbulColor.muted)
            .padding(.horizontal, KursbulSpacing.s3)
            .padding(.vertical, KursbulSpacing.s2)
            .background(KursbulColor.sunk, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
            .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
    }
}

/// The words of a conversation, as the web writes them (`chat/helpers.ts`).
enum ChatText {
    private static func step(_ status: ApplicationStatus?) -> String {
        let value = status?.rawValue ?? "UNKNOWN"
        return catalogText("chat.step.\(value)", fallback: enumText(status))
    }

    /// "Seçmeye çağrıldınız · 12 Aralık 17:00, Kadıköy · Kurs"
    static func step(_ event: MessageEventResponse) -> String {
        var parts = [step(event.status)]
        if event.status == .tryoutPending, let at = event.tryoutAt {
            parts.append([DayText.dayAndClock(at), event.tryoutPlace ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        }
        parts.append(event.courseName ?? "")
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The last thing said, "Siz: …" when it was ours.
    static func preview(_ row: ConversationResponse) -> String? {
        if let event = row.lastEvent {
            // The row already names the conversation's own course.
            let course = event.courseName == row.courseName ? nil : event.courseName
            return [step(event.status), course ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        guard let last = row.lastMessage, let text = last.preview else { return nil }
        return last.side == .user ? String(localized: "messages.you \(text)") : text
    }
}

/// The first message to a kurum (doc 21).
struct StartConversationView: View {
    let providerId: UUID
    let providerName: String?
    let courseId: UUID?
    let courseName: String?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    private static let limit = 2000
    @State private var body_ = ""
    @State private var runner = ActionRunner()
    @State private var started: UUID?

    var body: some View {
        KursbulForm {
            InfoRow(label: "chat.to", value: providerName)
            InfoRow(label: "chat.course", value: courseName)
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                TextField("thread.placeholder", text: $body_, axis: .vertical).lineLimit(4...10)
                CharactersLeft(text: body_, limit: Self.limit)
            }
            MessageButton(title: "action.send", isBusy: runner.isBusy) {
                Task {
                    await runner.run {
                        let id = try await appModel.api.accountId()
                        started = try await appModel.api.send(AccountChatEndpoints.start(
                            accountId: id, StartConversationRequest(providerId: providerId, courseId: courseId, body: body_))).id
                    }
                }
            }
            .disabled(body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || body_.count > Self.limit)
        }
        .pageTitle("course.message")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .navigationDestination(item: $started) { id in UserThreadScreen(conversationId: id) }
    }
}
