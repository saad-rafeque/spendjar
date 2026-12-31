/// Plain data models. Amounts are stored as integer minor units (paisa/cents)
/// so totals never accumulate floating point error.
library;

enum PaymentMethod {
  cash('Cash'),
  debitCard('Debit card'),
  creditCard('Credit card'),
  bankTransfer('Bank transfer'),
  mobileWallet('Mobile wallet'),
  other('Other');

  const PaymentMethod(this.label);
  final String label;

  static PaymentMethod? fromName(String? name) =>
      PaymentMethod.values.where((m) => m.name == name).firstOrNull;
}

class Expense {
  const Expense({
    required this.id,
    required this.amount,
    required this.title,
    required this.categoryId,
    required this.occurredAt,
    required this.hasTime,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
    this.paymentMethod,
    this.recurring = false,
  });

  final String id;

  /// Minor units, always positive.
  final int amount;
  final String title;
  final String categoryId;

  /// Local date (and time when [hasTime]) the money was spent.
  final DateTime occurredAt;
  final bool hasTime;
  final String? notes;
  final PaymentMethod? paymentMethod;
  final bool recurring;
  final DateTime createdAt;
  final DateTime updatedAt;

  Expense copyWith({
    int? amount,
    String? title,
    String? categoryId,
    DateTime? occurredAt,
    bool? hasTime,
    String? Function()? notes,
    PaymentMethod? Function()? paymentMethod,
    bool? recurring,
    DateTime? updatedAt,
  }) =>
      Expense(
        id: id,
        amount: amount ?? this.amount,
        title: title ?? this.title,
        categoryId: categoryId ?? this.categoryId,
        occurredAt: occurredAt ?? this.occurredAt,
        hasTime: hasTime ?? this.hasTime,
        notes: notes != null ? notes() : this.notes,
        paymentMethod: paymentMethod != null ? paymentMethod() : this.paymentMethod,
        recurring: recurring ?? this.recurring,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'amount': amount,
        'title': title,
        'category_id': categoryId,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'occurred_local': occurredAt.toIso8601String(),
        'has_time': hasTime ? 1 : 0,
        'notes': notes,
        'payment_method': paymentMethod?.name,
        'recurring': recurring ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as String,
        amount: m['amount'] as int,
        title: m['title'] as String,
        categoryId: m['category_id'] as String,
        // The calendar date and time as the user entered them. `occurred_at` alone
        // would move the expense to another day after changing time zone.
        occurredAt: DateTime.tryParse(m['occurred_local'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(m['occurred_at'] as int),
        hasTime: (m['has_time'] as int) == 1,
        notes: m['notes'] as String?,
        paymentMethod: PaymentMethod.fromName(m['payment_method'] as String?),
        recurring: (m['recurring'] as int) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
      );
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.position = 0,
    this.editedMs = 0,
  });

  final String id;
  final String name;

  /// Key into the curated icon set in `ui/category_style.dart`.
  final String icon;

  /// ARGB value from the restrained category palette.
  final int color;
  final int position;

  /// Last edit in epoch milliseconds; 0 for a built-in never touched.
  final int editedMs;

  static const otherId = 'other';

  bool sameLook(Category o) => name == o.name && icon == o.icon && color == o.color;

  Category copyWith({String? name, String? icon, int? color, int? editedMs}) => Category(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        position: position,
        editedMs: editedMs ?? this.editedMs,
      );

  Map<String, Object?> toMap() =>
      {'id': id, 'name': name, 'icon': icon, 'color': color, 'position': position, 'updated_at': editedMs};

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as String,
        name: m['name'] as String,
        icon: m['icon'] as String,
        color: m['color'] as int,
        position: m['position'] as int? ?? 0,
        editedMs: m['updated_at'] as int? ?? 0,
      );
}

/// A monthly spending limit for one category, or for all spending ([totalId]).
class Budget {
  const Budget({required this.categoryId, required this.amount, required this.updatedAt});

  /// Stands in for a category id in the budget for the whole month.
  static const totalId = 'total-budget';

  final String categoryId;

  /// Minor units, always positive.
  final int amount;
  final DateTime updatedAt;

  Map<String, Object?> toMap() =>
      {'category_id': categoryId, 'amount': amount, 'updated_at': updatedAt.millisecondsSinceEpoch};

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        categoryId: m['category_id'] as String,
        amount: m['amount'] as int,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
      );
}

enum RepeatEvery {
  week('Weekly', 'every week'),
  month('Monthly', 'every month'),
  year('Yearly', 'every year');

  const RepeatEvery(this.label, this.words);
  final String label;
  final String words;
}

/// An expense that adds itself again. Made from a normal expense and shares its
/// id; the ones it adds are called "id@date", so none is ever added twice.
class Repeat {
  const Repeat({
    required this.id,
    required this.amount,
    required this.title,
    required this.categoryId,
    required this.every,
    required this.start,
    required this.last,
    required this.updatedAt,
    this.paymentMethod,
    this.notes,
  });

  final String id;

  /// Minor units, always positive.
  final int amount;
  final String title;
  final String categoryId;
  final RepeatEvery every;
  final PaymentMethod? paymentMethod;
  final String? notes;

  /// Calendar day of the first expense; the others fall on the same day.
  final DateTime start;

  /// Everything due up to and including this day is done.
  final DateTime last;

  /// Last change by the user.
  final DateTime updatedAt;

  bool made(Expense e) => e.id == id || e.id.startsWith('$id@');

  Repeat copyWith({int? amount, String? categoryId, DateTime? last, DateTime? updatedAt}) => Repeat(
        id: id,
        amount: amount ?? this.amount,
        title: title,
        categoryId: categoryId ?? this.categoryId,
        every: every,
        start: start,
        last: last ?? this.last,
        updatedAt: updatedAt ?? this.updatedAt,
        paymentMethod: paymentMethod,
        notes: notes,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'amount': amount,
        'title': title,
        'category_id': categoryId,
        'every': every.name,
        'start': start.toIso8601String(),
        'last': last.toIso8601String(),
        'payment_method': paymentMethod?.name,
        'notes': notes,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Repeat.fromMap(Map<String, Object?> m) => Repeat(
        id: m['id'] as String,
        amount: m['amount'] as int,
        title: m['title'] as String,
        categoryId: m['category_id'] as String,
        every: RepeatEvery.values.byName(m['every'] as String),
        start: DateTime.parse(m['start'] as String),
        last: DateTime.parse(m['last'] as String),
        paymentMethod: PaymentMethod.fromName(m['payment_method'] as String?),
        notes: m['notes'] as String?,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
      );
}

/// One line in the udhaar (lending) book. A person's balance is everything
/// given minus everything received, so a repayment is just an entry the other way.
class Debt {
  const Debt({
    required this.id,
    required this.person,
    required this.amount,
    required this.gave,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
  });

  final String id;
  final String person;

  /// Minor units, always positive.
  final int amount;

  /// True when the user handed money over (lent it, or paid back a loan);
  /// false when the user received it.
  final bool gave;

  /// Calendar day.
  final DateTime date;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get signed => gave ? amount : -amount;

  Debt copyWith({DateTime? updatedAt}) => Debt(
        id: id,
        person: person,
        amount: amount,
        gave: gave,
        date: date,
        notes: notes,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'person': person,
        'amount': amount,
        'gave': gave ? 1 : 0,
        'date': date.toIso8601String(),
        'notes': notes,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Debt.fromMap(Map<String, Object?> m) => Debt(
        id: m['id'] as String,
        person: m['person'] as String,
        amount: m['amount'] as int,
        gave: m['gave'] == 1,
        date: DateTime.parse(m['date'] as String),
        notes: m['notes'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
      );
}

/// Muted, low-chroma palette so categories read as a family, not a rainbow.
const categoryPalette = <int>[
  0xFFD0B47C, // sand
  0xFF8EA3C2, // slate
  0xFFAD95BF, // mauve
  0xFF6FB0AA, // teal
  0xFFC98E9C, // rose
  0xFF8DB596, // sage
  0xFFB3C27A, // olive
  0xFFCB8A74, // clay
  0xFF9C9C92, // stone
];

const defaultCategories = <Category>[
  Category(id: 'food', name: 'Food', icon: 'food', color: 0xFFD0B47C, position: 0),
  Category(id: 'transport', name: 'Transport', icon: 'transport', color: 0xFF8EA3C2, position: 1),
  Category(id: 'shopping', name: 'Shopping', icon: 'shopping', color: 0xFFAD95BF, position: 2),
  Category(id: 'bills', name: 'Bills', icon: 'bills', color: 0xFF6FB0AA, position: 3),
  Category(id: 'entertainment', name: 'Entertainment', icon: 'entertainment', color: 0xFFC98E9C, position: 4),
  Category(id: 'health', name: 'Health', icon: 'health', color: 0xFF8DB596, position: 5),
  Category(id: 'education', name: 'Education', icon: 'education', color: 0xFFB3C27A, position: 6),
  Category(id: 'travel', name: 'Travel', icon: 'travel', color: 0xFFCB8A74, position: 7),
  Category(id: Category.otherId, name: 'Other', icon: 'other', color: 0xFF9C9C92, position: 99),
];

class Currency {
  const Currency(this.code, this.symbol, this.name);
  final String code;
  final String symbol;
  final String name;
}

const currencies = <Currency>[
  Currency('PKR', 'Rs.', 'Pakistani Rupee'),
  Currency('USD', r'$', 'US Dollar'),
  Currency('GBP', '£', 'British Pound'),
  Currency('EUR', '€', 'Euro'),
  Currency('AED', 'AED', 'UAE Dirham'),
  Currency('SAR', 'SAR', 'Saudi Riyal'),
  Currency('INR', '₹', 'Indian Rupee'),
];

Currency currencyFor(String code) =>
    currencies.firstWhere((c) => c.code == code, orElse: () => currencies.first);

enum AppThemeMode { system, light, dark }

/// Colour themes. [graphite] and [glass] are drawn by hand; the others are
/// Material 3 schemes generated from [seed]. [wallpaper] takes its seed from
/// the phone (Android 12+). [magma] to [frost] are moving scenes and always dark.
enum ColorTheme {
  graphite('Graphite', 0xFF14181A),
  magma('Magma', null),
  eclipse('Eclipse', null),
  aurora('Aurora', null),
  frost('Frost', null),
  glass('Glass', null),
  wallpaper('Wallpaper', null),
  ocean('Ocean', 0xFF1B6EC2),
  violet('Violet', 0xFF6750A4),
  rose('Rose', 0xFFB3265E),
  sunset('Sunset', 0xFFC2571A),
  forest('Forest', 0xFF2E7D4F),
  teal('Teal', 0xFF00838F),
  lime('Lime', 0xFF7D9A26);

  const ColorTheme(this.label, this.seed);
  final String label;
  final int? seed;
}

/// The cards of the Home screen, in their first order.
enum HomeCard {
  daily('Daily spending'),
  budgets('Budgets'),
  udhaar('Udhaar'),
  insights('This month'),
  recent('Recent expenses');

  const HomeCard(this.label);
  final String label;
}

/// Accent colours to choose from. Each is adjusted to stay readable.
const accentColors = <int>[0xFFFF5A36, 0xFFFF9F1C, 0xFFFFD23F, 0xFF3DDC84, 0xFF19D3DA, 0xFF3E8BFF, 0xFF8F6BFF, 0xFFFF4FA3, 0xFFFF3B5C];

const reminderMessages = <String>[
  "Have you recorded today's expenses?",
  'A minute to log today’s spending?',
  'Close the day: add any expenses you missed.',
];

/// The user's own account, for people who owe them money.
class PayAccount {
  const PayAccount({this.name = '', this.bank = '', this.number = ''});
  final String name;

  /// Bank or wallet, such as Meezan Bank or Easypaisa.
  final String bank;
  final String number;

  /// Without a number nobody can pay into it.
  bool get usable => number.isNotEmpty;
}

class Settings {
  const Settings({
    this.onboarded = false,
    this.currencyCode = 'PKR',
    this.themeMode = AppThemeMode.dark,
    this.colorTheme = ColorTheme.graphite,
    this.reminderEnabled = true,
    this.reminderHour = 22,
    this.reminderMinute = 0,
    this.reminderDays = const {1, 2, 3, 4, 5, 6, 7},
    this.reminderMessage = "Have you recorded today's expenses?",
    this.appLock = false,
    this.accent,
    this.cardFill,
    this.movingScene = true,
    this.homeCards = HomeCard.values,
    this.hiddenCards = const {},
    this.widgetTheme,
    this.widgetFill = 0.5,
  });

  final bool onboarded;
  final String currencyCode;
  final AppThemeMode themeMode;
  final ColorTheme colorTheme;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  /// ISO weekdays, 1 = Monday … 7 = Sunday (matches [DateTime.weekday]).
  final Set<int> reminderDays;
  final String reminderMessage;

  /// Ask for a fingerprint, face or the phone's PIN before showing anything.
  final bool appLock;

  /// The user's own accent colour, or null for the theme's.
  final int? accent;

  /// How solid cards are over a scene or glass theme, 0..1. Null: as designed.
  final double? cardFill;

  /// Lets the scene themes move.
  final bool movingScene;

  /// The cards of Home, top to bottom, and the ones left out.
  final List<HomeCard> homeCards;
  final Set<HomeCard> hiddenCards;

  /// Look of the home-screen widgets; null follows the app.
  final ColorTheme? widgetTheme;

  /// How solid the widgets are, 0..1. At 0 the wallpaper shows through.
  final double widgetFill;

  Currency get currency => currencyFor(currencyCode);

  Settings copyWith({
    bool? onboarded,
    String? currencyCode,
    AppThemeMode? themeMode,
    ColorTheme? colorTheme,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    Set<int>? reminderDays,
    String? reminderMessage,
    bool? appLock,
    int? Function()? accent,
    double? cardFill,
    bool? movingScene,
    List<HomeCard>? homeCards,
    Set<HomeCard>? hiddenCards,
    ColorTheme? Function()? widgetTheme,
    double? widgetFill,
  }) =>
      Settings(
        onboarded: onboarded ?? this.onboarded,
        currencyCode: currencyCode ?? this.currencyCode,
        themeMode: themeMode ?? this.themeMode,
        colorTheme: colorTheme ?? this.colorTheme,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        reminderDays: reminderDays ?? this.reminderDays,
        reminderMessage: reminderMessage ?? this.reminderMessage,
        appLock: appLock ?? this.appLock,
        accent: accent == null ? this.accent : accent(),
        cardFill: cardFill ?? this.cardFill,
        movingScene: movingScene ?? this.movingScene,
        homeCards: homeCards ?? this.homeCards,
        hiddenCards: hiddenCards ?? this.hiddenCards,
        widgetTheme: widgetTheme == null ? this.widgetTheme : widgetTheme(),
        widgetFill: widgetFill ?? this.widgetFill,
      );
}
