import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/analytics.dart';
import '../domain/udhaar_message.dart';
import '../services/native.dart';
import '../state/app_state.dart';
import 'motion.dart';
import 'widgets.dart';

/// Shows a ready message to [person] about the open balance, to send in WhatsApp.
Future<void> showUdhaarMessage(BuildContext context, PersonBalance person) => showAppSheet(context, (_) => _MessageSheet(person));

class _MessageSheet extends StatefulWidget {
  const _MessageSheet(this.person);
  final PersonBalance person;

  @override
  State<_MessageSheet> createState() => _MessageSheetState();
}

class _MessageSheetState extends State<_MessageSheet> {
  var _style = MessageStyle.polite;
  bool _withAccount = true;
  bool _opening = false;

  /// The text on the clipboard, so another style or account shows Copy again.
  String? _copied;

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = text);
  }

  Future<void> _send(String text, Future<bool> Function() open) async {
    if (_opening) return;
    _opening = true;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Without that app, the phone's own list of apps.
      if (!await open()) await SharePlus.instance.share(ShareParams(text: text));
      if (mounted) navigator.pop();
    } catch (e) {
      debugPrint('opening the message failed: $e');
      if (mounted) navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text("The message couldn't be opened. Please try again.")));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).payAccount;
    final person = widget.person;
    final owedToMe = person.balance > 0;
    final text = udhaarMessage(person, _style, account: _withAccount ? account : null, myName: account.name);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(owedToMe ? 'Ask for payment' : 'Ask for account number', style: context.text.titleLarge),
          const SizedBox(height: 16),
          Rise(
            order: 1,
            child: Segmented(
              values: MessageStyle.values,
              selected: _style,
              label: (s) => switch (s) {
                MessageStyle.short => 'Short',
                MessageStyle.polite => 'Polite',
                MessageStyle.formal => 'Formal',
              },
              onSelected: (s) => setState(() => _style = s),
            ),
          ),
          const SizedBox(height: 14),
          Rise(order: 3, child: _Bubble(text)),
          if (owedToMe) ...[
            const SizedBox(height: 6),
            Rise(
              order: 5,
              child: account.usable
                  ? SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _withAccount,
                      onChanged: (on) => setState(() => _withAccount = on),
                      title: Text('Include my account details', style: context.text.bodyLarge),
                    )
                  : ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(LucideIcons.landmark, size: 20, color: context.palette.textMuted),
                      title: Text('Add my account details', style: context.text.bodyLarge),
                      subtitle: Text('So they know where to send it', style: context.text.bodySmall),
                      trailing: Icon(LucideIcons.chevronRight, size: 18, color: context.palette.textFaint),
                      onTap: () => showPayAccountSheet(context),
                    ),
            ),
          ],
          const SizedBox(height: 16),
          Rise(
            order: 7,
            child: Squish(
              child: FilledButton.icon(
                onPressed: () => _send(text, () => Native.openWhatsApp(text)),
                icon: const Icon(LucideIcons.messageCircle, size: 18),
                label: const Text('Open WhatsApp'),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Rise(
            order: 8,
            child: Row(
              children: [
                Expanded(
                  child: _Other(
                    icon: _copied == text ? LucideIcons.check : LucideIcons.copy,
                    label: _copied == text ? 'Copied' : 'Copy',
                    onTap: () => _copy(text),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Other(
                    icon: LucideIcons.mail,
                    label: 'Email',
                    onTap: () => _send(
                      text,
                      () => Native.openEmail(subject: owedToMe ? 'Payment reminder' : 'Request for account details', text: text),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              'You choose who gets it, and can still change the text there.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// A quieter way to send. A new icon and label grow in over the old ones.
class _Other extends StatelessWidget {
  const _Other({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Squish(
      child: FilledButton.tonal(
        onPressed: onTap,
        style: FilledButton.styleFrom(backgroundColor: p.field, foregroundColor: p.text, side: BorderSide(color: p.hairline)),
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: stillMotion(context) ? 0 : 320),
          switchInCurve: flow,
          transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.7, end: 1.0).animate(a), child: child)),
          child: Row(
            key: ValueKey(label),
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 8),
              Flexible(child: FitText(label)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The message as a chat bubble. A new text washes in word by word while the
/// bubble flows to its new height.
class _Bubble extends StatelessWidget {
  const _Bubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = stillMotion(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.field,
        border: Border.all(color: p.hairline),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(5),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: AnimatedSize(
        duration: Duration(milliseconds: still ? 1 : 420),
        curve: flow,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: double.infinity,
          child: Entrance(
            key: ValueKey(text),
            duration: const Duration(milliseconds: 650),
            builder: (context, t, _) => _words(context, t),
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context, double t) {
    final style = context.text.bodyLarge!.copyWith(height: 1.45);
    if (t >= 1) return Text(text, style: style);
    final words = RegExp(r'\S+\s*').allMatches(text).map((m) => m[0]!).toList();
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, w) in words.indexed)
            TextSpan(
              text: w,
              style: TextStyle(color: style.color!.withValues(alpha: style.color!.a * waveAt(t, i, words.length))),
            ),
        ],
      ),
      style: style,
    );
  }
}

/// Edits the user's own account, which payment requests can carry.
Future<void> showPayAccountSheet(BuildContext context) => showAppSheet(context, (_) => const _PayAccountSheet());

class _PayAccountSheet extends StatefulWidget {
  const _PayAccountSheet();

  @override
  State<_PayAccountSheet> createState() => _PayAccountSheetState();
}

class _PayAccountSheetState extends State<_PayAccountSheet> {
  late final PayAccount _old = AppScope.read(context).payAccount;
  late final _name = TextEditingController(text: _old.name);
  late final _bank = TextEditingController(text: _old.bank);
  late final _number = TextEditingController(text: _old.number);
  String? _numberError;

  @override
  void dispose() {
    _name.dispose();
    _bank.dispose();
    _number.dispose();
    super.dispose();
  }

  static String _clean(TextEditingController c) => c.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _save() async {
    final account = PayAccount(name: _clean(_name), bank: _clean(_bank), number: _clean(_number));
    if (!account.usable) return setState(() => _numberError = 'Enter an account number');
    await AppScope.read(context).setPayAccount(account);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await AppScope.read(context).setPayAccount(const PayAccount());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('My account details', style: context.text.titleLarge),
        const SizedBox(height: 6),
        Text(
          'Added to a message only when you ask someone to pay you. '
          "They stay on this phone and are not in $appName's backup files or Google Drive sync.",
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Your name'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _bank,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Bank or wallet'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _number,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() => _numberError = null),
          decoration: InputDecoration(labelText: 'Account number or IBAN', errorText: _numberError),
        ),
        const SizedBox(height: 22),
        FilledButton(onPressed: _save, child: const Text('Save')),
        if (_old.usable)
          Center(
            child: TextButton(
              onPressed: _remove,
              style: TextButton.styleFrom(foregroundColor: context.palette.danger),
              child: const Text('Remove'),
            ),
          ),
      ],
    ),
  );
}
