import KursbulKit
import SwiftUI

// One chat thread of the Kurum (web `MessagesView`, API doc 21).

/// Reads the thread first, then shows the conversation.
struct ThreadScreen: View {
    let provider: ProviderSummary
    let threadId: UUID
    let api: APIClient
    @State private var model: ResourceModel<ConversationRow>

    init(provider: ProviderSummary, threadId: UUID, api: APIClient) {
        self.provider = provider
        self.threadId = threadId
        self.api = api
        let id = provider.id
        _model = State(initialValue: ResourceModel { try await api.send(PanelDetailsAPI.conversation(id, threadId)) })
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading: ProgressView()
            case .forbidden(let code): Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
            case .failed:
                VStack(spacing: 12) {
                    Text("page.failed").font(KursbulFont.body)
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded(let row):
                ThreadView(provider: provider, row: row, api: api)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KursbulColor.background)
        .navyBar()
        .task { await model.loadIfNeeded() }
    }
}

struct ThreadView: View {
    private let provider: ProviderSummary
    @State private var model: ThreadModel
    @State private var draft = ""
    @State private var confirmBlock = false
    @State private var reportedMessage: UUID?

    init(provider: ProviderSummary, row: ConversationRow, api: APIClient) {
        self.provider = provider
        _model = State(initialValue: ThreadModel(api: api, providerId: provider.id, thread: row))
    }

    private static let limit = 2000

    var body: some View {
        VStack(spacing: 0) {
            if let course = model.thread.courseId, let name = model.thread.courseName {
                ThreadLinks { ThreadLink(verbatim: name, symbol: "book") { PanelRouteView(route: .course(course), provider: provider) } }
            }
            messages
            composer
        }
        .background(KursbulColor.background)
        .navyBar()
        .navigationTitle("\(model.thread.userFirstName) \(model.thread.userLastName)")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if model.isBlocked {
                        Button("thread.unblock") { Task { await model.unblock() } }
                    } else {
                        Button("thread.block", role: .destructive) { confirmBlock = true }
                    }
                } label: {
                    Label("thread.menu", systemImage: "ellipsis")
                }
            }
        }
        .task { await model.loadIfNeeded() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                await model.poll()
            }
        }
        .reportSheet($reportedMessage, type: .message)
        .confirmationDialog("thread.block.title", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("thread.block", role: .destructive) { Task { await model.block() } }
        } message: {
            Text("thread.block.message")
        }
        .alert("act.err.title", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.clearActionError() } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            if let error = model.actionError { Text(panelErrorText(error)) }
        }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: KursbulSpacing.s2) { // not lazy: a lazy stack guesses heights and opens above the last message
                    if model.hasOlder {
                        Button("thread.older") { Task { await model.loadOlder() } }
                            .font(KursbulFont.body)
                            .frame(minHeight: KursbulSpacing.tapTarget)
                    }
                    if let code = model.forbidden {
                        Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                    } else if model.failed {
                        Text("page.failed").font(KursbulFont.body)
                        Button("action.retry") { Task { await model.load() } }
                    } else if model.isLoading && model.messages.isEmpty {
                        ProgressView().padding()
                    } else if model.messages.isEmpty {
                        Text("thread.empty").font(KursbulFont.body).foregroundStyle(KursbulColor.muted).padding()
                    }
                    ForEach(model.messages) { message in
                        MessageBubble(provider: provider, message: message, report: { reportedMessage = message.id }).id(message.id)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: model.messages.last?.id) { _, last in
                guard let last else { return }
                withAnimation { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }

    @ViewBuilder private var composer: some View {
        if model.canSend {
            ChatComposer(placeholder: "thread.placeholder", draft: $draft, limit: Self.limit, isBusy: model.isBusy) {
                let text = draft
                if await model.send(text) { draft = "" }
            }
        } else {
            Text(model.isBlocked ? "thread.blockedByMe" : "thread.cannotSend")
                .font(KursbulFont.body)
                .foregroundStyle(KursbulColor.muted)
                .frame(maxWidth: .infinity)
                .padding()
        }
    }
}

private struct MessageBubble: View {
    let provider: ProviderSummary
    let message: ChatMessage
    /// Reporting is offered for the other side's messages only; step lines cannot be reported (doc 21).
    let report: () -> Void

    var body: some View {
        if message.isEvent, let event = message.event {
            if let application = event.applicationId {
                NavigationLink { PanelRouteView(route: .application(application), provider: provider) } label: { line(event) }.buttonStyle(.plain)
            } else {
                line(event)
            }
        } else {
            ChatBubble(text: message.body ?? "", own: message.own, date: message.createdAt)
            .contextMenu {
                if !message.own {
                    Button("report.message", systemImage: "exclamationmark.bubble", role: .destructive, action: report)
                }
            }
            .accessibilityAction(named: Text("report.message")) { if !message.own { report() } }
        }
    }

    private func line(_ event: ChatEvent) -> some View {
            VStack(spacing: 2) {
                Text("thread.event \(String(localized: String.LocalizationValue("status.app." + event.status.rawValue))) \(event.courseName ?? "")")
                if let at = event.tryoutAt, let place = event.tryoutPlace {
                    Text("thread.eventTryout \(dateTimeText(at) ?? "") \(place)")
                }
            }
            .font(KursbulFont.body)
            .foregroundStyle(KursbulColor.muted)
            .frame(maxWidth: .infinity, minHeight: event.applicationId == nil ? nil : KursbulSpacing.tapTarget)
            .multilineTextAlignment(.center)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
    }
}
