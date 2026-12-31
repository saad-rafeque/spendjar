import '../core/format.dart';
import '../data/models.dart';
import 'analytics.dart';

enum MessageStyle { short, polite, formal }

const _maxListed = 6;

/// A message about everything still open with [p]: asks for their account
/// number when the user owes them, and for the money when they owe the user.
/// [account] is added only when they owe the user; pass null to leave it out.
String udhaarMessage(PersonBalance p, MessageStyle style, {PayAccount? account, String myName = ''}) {
  final open = openDebts(p.entries);
  final total = fmt.money(p.balance);
  final one = open.length == 1 ? open.single : null;
  final sum = one != null && one.left < one.debt.amount ? 'the remaining $total' : total;

  String why(Debt d) {
    final notes = d.notes?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    return notes.isEmpty ? '' : ' ($notes)';
  }

  // One entry reads as part of the sentence, several as a list below it.
  final from = one == null ? '' : ' from ${fmt.date(one.debt.date)}${why(one.debt)}';
  final list = one != null
      ? ''
      : [
          '\n',
          for (final o in open.take(_maxListed))
            '• ${fmt.money(o.left)}${o.left < o.debt.amount ? ' left' : ''}, ${fmt.date(o.debt.date)}${why(o.debt)}',
          if (open.length > _maxListed) '• and ${open.length - _maxListed} more',
        ].join('\n');

  final signature = myName.isEmpty ? '' : '\n\nRegards,\n$myName';
  if (p.balance < 0) {
    return switch (style) {
      MessageStyle.short => 'Hi ${p.name}, I have to send you $sum$from. Please tell me your account number.$list',
      MessageStyle.polite =>
        "Hi ${p.name}, hope you're doing well. I'd like to send you $sum that I owe you$from. "
            'Could you please share your account number? Thank you!$list',
      MessageStyle.formal =>
        'Dear ${p.name},\n\nI would like to pay you $sum that I owe you$from.$list\n\n'
            'Kindly share your account title, bank and account number so that I can make the transfer.$signature',
    };
  }
  final pay = account == null || !account.usable
      ? ''
      : [
          '\n',
          if (account.name.isNotEmpty) 'Account title: ${account.name}',
          if (account.bank.isNotEmpty) 'Bank: ${account.bank}',
          'Account number: ${account.number}',
        ].join('\n');
  return switch (style) {
    MessageStyle.short => 'Hi ${p.name}, please send me $sum$from.$list$pay',
    MessageStyle.polite =>
      "Hi ${p.name}, hope you're doing well. This is a gentle reminder about $sum$from. "
          'Could you please send it when it suits you? Thank you!$list$pay',
    MessageStyle.formal =>
      'Dear ${p.name},\n\nThis is a reminder that $sum$from is outstanding.$list\n\n'
          'Kindly arrange the payment at your earliest convenience.$pay$signature',
  };
}
