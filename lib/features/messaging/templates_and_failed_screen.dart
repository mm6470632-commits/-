import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/success_checkmark_dialog.dart';
import 'failed_message.dart';
import 'message_template.dart';
import 'messaging_service.dart';

class TemplatesAndFailedScreen extends StatefulWidget {
  final AppUser currentUser;
  final MessagingService messagingService;

  const TemplatesAndFailedScreen({
    super.key,
    required this.currentUser,
    required this.messagingService,
  });

  @override
  State<TemplatesAndFailedScreen> createState() =>
      _TemplatesAndFailedScreenState();
}

class _TemplatesAndFailedScreenState extends State<TemplatesAndFailedScreen> {
  final _saleCtrl = TextEditingController();
  final _collCtrl = TextEditingController();
  bool _loadedTemplates = false;

  @override
  void dispose() {
    _saleCtrl.dispose();
    _collCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    return DefaultTabController(
      length: widget.currentUser.isOwner ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الرسائل والقوالب'),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              const Tab(text: 'الرسائل الفاشلة'),
              if (widget.currentUser.isOwner) const Tab(text: 'قوالب الرسائل'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StreamBuilder<List<FailedMessage>>(
              stream: widget.messagingService.repo.watchFailedMessages(
                distributorId: widget.currentUser.isOwner
                    ? null
                    : widget.currentUser.uid,
              ),
              builder: (context, snap) {
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return const Center(
                    child: Text('لا توجد رسائل فاشلة'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final m = list[i];
                    return Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.sms_failed,
                          color: AppTheme.debitRed,
                        ),
                        title: Text(
                          '${m.recipientLabel} (${m.recipientPhone})',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${fmt.format(m.createdAt)} | محاولات: ${m.retryCount}\n${m.error}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.refresh,
                                color: AppTheme.primaryBlue,
                              ),
                              tooltip: 'إعادة إرسال SMS',
                              onPressed: () async {
                                final ok = await widget.messagingService
                                    .retryFailedMessage(m);
                                if (context.mounted && ok) {
                                  await SuccessCheckmarkDialog.show(
                                    context,
                                    'تمت إعادة الإرسال بنجاح',
                                  );
                                }
                              },
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.chat,
                                color: AppTheme.creditGreen,
                              ),
                              tooltip: 'إرسال عبر واتساب',
                              onPressed: () {
                                widget.messagingService.whatsAppSender
                                    .sendMessage(
                                  phone: m.recipientPhone,
                                  message: m.body,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            if (widget.currentUser.isOwner)
              StreamBuilder<MessageTemplates>(
                stream: widget.messagingService.repo.watchTemplates(),
                builder: (context, snap) {
                  if (snap.hasData && !_loadedTemplates) {
                    _saleCtrl.text = snap.data!.saleTemplate;
                    _collCtrl.text = snap.data!.collectionTemplate;
                    _loadedTemplates = true;
                  }
                  return ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      const Text(
                        'المتغيرات المتاحة: {distributor} {grocery} {items} {amount} {previousBalance} {currentBalance} {date} {txId}',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _saleCtrl,
                        maxLines: 7,
                        decoration: const InputDecoration(
                          labelText: 'قالب رسالة البيع',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _collCtrl,
                        maxLines: 7,
                        decoration: const InputDecoration(
                          labelText: 'قالب رسالة التحصيل',
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () async {
                          await widget.messagingService.repo.saveTemplates(
                            MessageTemplates(
                              saleTemplate: _saleCtrl.text,
                              collectionTemplate: _collCtrl.text,
                            ),
                          );
                          if (context.mounted) {
                            await SuccessCheckmarkDialog.show(
                              context,
                              'تم حفظ قوالب الرسائل',
                            );
                          }
                        },
                        child: const Text('حفظ القوالب'),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
