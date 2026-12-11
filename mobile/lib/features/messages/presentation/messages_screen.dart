import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/messages_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final _searchController = TextEditingController();
  final _messageController = TextEditingController();

  List<MessageContactDto> _contacts = const [];
  MessageContactDto? _selectedContact;
  List<CampusMessageDto> _messages = const [];
  bool _loadingContacts = true;
  bool _loadingThread = false;
  bool _sending = false;
  String? _error;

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
      final list = await ref
          .read(messagesRepositoryProvider)
          .fetchContacts(query: query);
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _loadingContacts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingContacts = false;
      });
    }
  }

  Future<void> _openThread(MessageContactDto contact) async {
    setState(() {
      _selectedContact = contact;
      _loadingThread = true;
      _error = null;
    });
    try {
      final msgs = await ref
          .read(messagesRepositoryProvider)
          .fetchThread(contact.userId);
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _loadingThread = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingThread = false;
      });
    }
  }

  Future<void> _send() async {
    final peer = _selectedContact;
    final text = _messageController.text.trim();
    if (peer == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await ref
          .read(messagesRepositoryProvider)
          .sendMessage(recipientUserId: peer.userId, body: text);
      if (!mounted) return;
      _messageController.clear();
      setState(() {
        _messages = [..._messages, sent];
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _sending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final peer = _selectedContact;
    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(peer == null ? 'Campus Messages' : peer.fullName),
        leading: peer != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() => _selectedContact = null);
                  _loadContacts(_searchController.text);
                },
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => peer == null
                ? _loadContacts(_searchController.text)
                : _openThread(peer),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: peer == null ? _buildContactsView() : _buildThreadView()
      ),
    );
  }

  Widget _buildContactsView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchController,
            onSubmitted: _loadContacts,
            decoration: InputDecoration(
              hintText: 'Search by Unique ID or name...',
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
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: _loadingContacts
              ? const Center(child: CircularProgressIndicator())
              : _contacts.isEmpty
              ? const Center(child: Text('No contacts available yet.'))
              : ListView.separated(
                  itemCount: _contacts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final c = _contacts[index];
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          c.fullName.isNotEmpty
                              ? c.fullName[0].toUpperCase()
                              : '?',
                        ),
                      ),
                      title: Text(c.fullName),
                      subtitle: Text(
                        c.uniqueId.isNotEmpty
                            ? '${c.subtitle} · ${c.uniqueId}'
                            : c.subtitle,
                      ),
                      trailing: c.unreadCount > 0
                          ? Badge(label: Text('${c.unreadCount}'))
                          : const Icon(Icons.chevron_right),
                      onTap: () => _openThread(c),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildThreadView() {
    return Column(
      children: [
        Expanded(
          child: _loadingThread
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
              ? const Center(
                  child: Text('No messages yet. Say hello to start chatting.'),
                )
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
                              : Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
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
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Write a message...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _sending ? null : _send,
                  child: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
