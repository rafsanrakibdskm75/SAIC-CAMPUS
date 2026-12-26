import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_error_helper.dart';
import '../data/messages_repository.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../app/theme/saic_tokens.dart';
import '../../../l10n/app_localizations.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final _searchController = TextEditingController();
  final _messageController = TextEditingController();

  List<MessageContactDto> _contacts = const [];
  MessageContactDto? _selectedContact;
  List<CampusMessageDto> _messages = const [];
  bool _loadingContacts = true;
  bool _loadingThread = false;
  bool _sending = false;
  String? _error;
  bool _sendFailed = false;
  final Map<String, String> _drafts = {};

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadContacts([String query = '']) async {
    setState(() {
      _loadingContacts = true;
      _error = null;
    });
    try {
      final list = await context
          .read<MessagesRepository>()
          .fetchContacts(query: query);
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _loadingContacts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SaicApiError.message(e, fallback: 'Could not load contacts.');
        _loadingContacts = false;
      });
    }
  }

  Future<void> _openThread(MessageContactDto contact) async {
    setState(() {
      if (_selectedContact?.userId != contact.userId) {
        final previous = _selectedContact;
        if (previous != null) {
          _drafts[previous.userId] = _messageController.text;
        }
        _messageController.text = _drafts[contact.userId] ?? '';
        _messages = const [];
      }
      _selectedContact = contact;
      _loadingThread = true;
      _error = null;
      _sendFailed = false;
    });
    try {
      final msgs = await context
          .read<MessagesRepository>()
          .fetchThread(contact.userId);
      if (!mounted || _selectedContact?.userId != contact.userId) return;
      setState(() {
        _messages = msgs;
        _loadingThread = false;
      });
    } catch (e) {
      if (!mounted || _selectedContact?.userId != contact.userId) return;
      setState(() {
        _error = SaicApiError.message(
          e,
          fallback: 'Could not load conversation.',
        );
        _loadingThread = false;
      });
    }
  }

  Future<void> _send() async {
    final peer = _selectedContact;
    final text = _messageController.text.trim();
    if (peer == null || text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _sendFailed = false;
      _error = null;
    });
    try {
      final sent = await context
          .read<MessagesRepository>()
          .sendMessage(recipientUserId: peer.userId, body: text);
      if (!mounted) return;
      _messageController.clear();
      _drafts.remove(peer.userId);
      setState(() {
        _messages = [..._messages, sent];
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SaicApiError.message(e, fallback: 'Could not send message.');
        _sendFailed = true;
        _sending = false;
      });
    }
  }

  void _closeThread(MessageContactDto peer) {
    setState(() {
      _drafts[peer.userId] = _messageController.text;
      _messageController.clear();
      _selectedContact = null;
      _messages = const [];
      _sendFailed = false;
    });
    _loadContacts(_searchController.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final peer = _selectedContact;
    return PopScope(
      canPop: peer == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && peer != null && !_sending) {
          _closeThread(peer);
        }
      },
      child: Scaffold(
        appBar: SaicPageAppBar(
          title: Text(peer == null ? l10n.campusMessagesTitle : peer.fullName),
          leading: peer != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _sending ? null : () => _closeThread(peer),
                )
              : null,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.refreshStatusButton,
              onPressed: _sending
                  ? null
                  : () => peer == null
                        ? _loadContacts(_searchController.text)
                        : _openThread(peer),
            ),
          ],
        ),
        body: SaicLayeredBody(
          child: peer == null ? _buildContactsView() : _buildThreadView(),
        ),
      ),
    );
  }

  Widget _buildContactsView() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchController,
            onSubmitted: _loadContacts,
            decoration: InputDecoration(
              hintText: l10n.campusSearchContacts,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => _loadContacts(_searchController.text),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SaicErrorState(
              message: _error!,
              retryLabel: l10n.retryButton,
              onRetry: () => _loadContacts(_searchController.text),
            ),
          ),
        Expanded(
          child: _loadingContacts
              ? const SaicLoadingView()
              : _contacts.isEmpty
              ? Center(child: Text(l10n.campusNoContacts))
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SaicSpacing.md,
                    vertical: SaicSpacing.xs,
                  ),
                  itemCount: _contacts.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: SaicSpacing.xs),
                  itemBuilder: (context, index) {
                    final c = _contacts[index];
                    return SaicStaggeredEntrance(
                      index: index,
                      child: SaicSurfaceCard(
                        onTap: () => _openThread(c),
                        child: Row(
                          children: [
                            const SaicIconBadge(
                              icon: Icons.chat_bubble_outline,
                              size: 40,
                              iconSize: 20,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    c.uniqueId.isNotEmpty
                                        ? '${c.subtitle} · ${c.uniqueId}'
                                        : c.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: SaicSpacing.xs),
                            c.unreadCount > 0
                                ? Badge(label: Text('${c.unreadCount}'))
                                : Icon(
                                    Icons.chevron_right_rounded,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildThreadView() {
    final l10n = AppLocalizations.of(context)!;
    final error = _error;
    return Column(
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SaicSpacing.md),
            child: _sendFailed
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SaicInlineFeedback(
                        message: l10n.campusMessageFailed,
                        tone: SaicTone.danger,
                      ),
                      TextButton(
                        onPressed: _sending ? null : _send,
                        child: Text(l10n.retryButton),
                      ),
                    ],
                  )
                : SaicErrorState(
                    message: error,
                    retryLabel: l10n.retryButton,
                    onRetry: () => _openThread(_selectedContact!),
                  ),
          ),
        Expanded(
          child: _loadingThread
              ? const SaicLoadingView()
              : _messages.isEmpty
              ? Center(child: Text(l10n.campusNoMessages))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final m = _messages[index];
                    return Align(
                      alignment: m.isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        constraints: const BoxConstraints(maxWidth: 290),
                        decoration: BoxDecoration(
                          color: m.isMine
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.surface,
                          border: m.isMine
                              ? null
                              : Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.outlineVariant,
                                ),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: Radius.circular(m.isMine ? 16 : 4),
                            bottomRight: Radius.circular(m.isMine ? 4 : 16),
                          ),
                        ),
                        child: Text(
                          m.body,
                          style: TextStyle(
                            color: m.isMine
                                ? Theme.of(context).colorScheme.onPrimary
                                : null,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    enabled: !_sending,
                    onChanged: (value) {
                      if (_sendFailed) {
                        setState(() {
                          _sendFailed = false;
                          _error = null;
                        });
                      }
                    },
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: l10n.campusWriteMessage,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  tooltip: l10n.campusSendMessage,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
