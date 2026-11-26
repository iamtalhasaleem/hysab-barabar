import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import 'account_type.dart';

/// Icons users can pick for categories, accounts, goals and events.
const iconCatalog = <String, IconData>{
  // food
  'restaurant': Icons.restaurant_rounded,
  'fastfood': Icons.fastfood_rounded,
  'cafe': Icons.local_cafe_rounded,
  'pizza': Icons.local_pizza_rounded,
  'bakery': Icons.bakery_dining_rounded,
  'icecream': Icons.icecream_rounded,
  'bar': Icons.local_bar_rounded,
  'meal': Icons.set_meal_rounded,
  'grocery': Icons.shopping_basket_rounded,
  'cart': Icons.shopping_cart_rounded,
  // transport
  'car': Icons.directions_car_rounded,
  'bus': Icons.directions_bus_rounded,
  'taxi': Icons.local_taxi_rounded,
  'bike': Icons.two_wheeler_rounded,
  'train': Icons.train_rounded,
  'flight': Icons.flight_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'repair': Icons.build_rounded,
  'boat': Icons.directions_boat_rounded,
  // home & bills
  'home': Icons.home_rounded,
  'apartment': Icons.apartment_rounded,
  'furniture': Icons.chair_rounded,
  'key': Icons.key_rounded,
  'tools': Icons.handyman_rounded,
  'cleaning': Icons.cleaning_services_rounded,
  'bill': Icons.receipt_long_rounded,
  'electric': Icons.bolt_rounded,
  'water': Icons.water_drop_rounded,
  'wifi': Icons.wifi_rounded,
  'phone': Icons.smartphone_rounded,
  'tv': Icons.tv_rounded,
  'gas': Icons.local_fire_department_rounded,
  // health & learning
  'heart': Icons.favorite_rounded,
  'medical': Icons.medical_services_rounded,
  'medicine': Icons.medication_rounded,
  'fitness': Icons.fitness_center_rounded,
  'spa': Icons.spa_rounded,
  'school': Icons.school_rounded,
  'book': Icons.menu_book_rounded,
  // shopping & fun
  'shopping': Icons.shopping_bag_rounded,
  'clothes': Icons.checkroom_rounded,
  'devices': Icons.devices_rounded,
  'headphones': Icons.headphones_rounded,
  'watch': Icons.watch_rounded,
  'diamond': Icons.diamond_rounded,
  'movie': Icons.movie_rounded,
  'games': Icons.sports_esports_rounded,
  'music': Icons.music_note_rounded,
  'sports': Icons.sports_soccer_rounded,
  'party': Icons.celebration_rounded,
  'beach': Icons.beach_access_rounded,
  // people & giving
  'family': Icons.family_restroom_rounded,
  'kids': Icons.child_care_rounded,
  'pets': Icons.pets_rounded,
  'person': Icons.person_rounded,
  'charity': Icons.volunteer_activism_rounded,
  'gift': Icons.card_giftcard_rounded,
  'mosque': Icons.mosque_rounded,
  // money
  'cash': Icons.payments_rounded,
  'savings': Icons.savings_rounded,
  'bank': Icons.account_balance_rounded,
  'invest': Icons.trending_up_rounded,
  'work': Icons.work_rounded,
  'store': Icons.store_rounded,
  'invoice': Icons.request_quote_rounded,
  'exchange': Icons.currency_exchange_rounded,
  'coin': Icons.paid_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'card': Icons.credit_card_rounded,
  'other': Icons.category_rounded,
  'income': Icons.south_west_rounded,
};

/// Soft colors users can pick from.
const pickerColors = <Color>[
  Color(0xFF8CC7B5), Color(0xFFF2B5A0), Color(0xFFB9AEE0), Color(0xFF9CC9E8),
  Color(0xFFF4DE96), Color(0xFFE9A5C3), Color(0xFFA6D8A0), Color(0xFFD9BF9C),
  Color(0xFFF29E9E), Color(0xFF8FB0E8), Color(0xFFC8E27F), Color(0xFFC4C4D0),
  Color(0xFF7FD1D9), Color(0xFFF5C27A), Color(0xFFB48FD9), Color(0xFFE88FA0),
  Color(0xFF86C9A0), Color(0xFF8AA0C8),
];

const _keywordIcons = <String, List<String>>{
  'restaurant': ['food', 'eat', 'dining', 'restaurant', 'drink', 'lunch', 'dinner', 'breakfast', 'snack', 'tea', 'chai', 'juice', 'burger', 'pizza'],
  'grocery': ['grocer', 'ration', 'sabzi', 'vegetable', 'milk', 'egg', 'bread', 'fruit', 'meat', 'chicken', 'rice', 'atta', 'flour', 'oil', 'sugar', 'dairy', 'doodh', 'anda'],
  'fuel': ['fuel', 'petrol', 'diesel', 'cng'],
  'repair': ['maintenance', 'repair', 'service', 'mechanic', 'tyre'],
  'car': ['transport', 'car', 'taxi', 'uber', 'careem', 'bus', 'vehicle'],
  'bill': ['bill', 'utilit', 'electric', 'gas', 'water', 'internet', 'installment', 'install'],
  'phone': ['mobile', 'phone', 'recharge', 'load'],
  'shopping': ['shop', 'cloth', 'electronic', 'amazon', 'daraz'],
  'medical': ['health', 'medic', 'doctor', 'hospital', 'ashoo'],
  'school': ['educat', 'school', 'fee', 'tuition', 'course'],
  'gift': ['gift', 'eid', 'wedding'],
  'charity': ['donat', 'charity', 'zakat', 'sadaqa'],
  'family': ['family', 'mama', 'papa', 'kids', 'parents', 'wife', 'brother', 'sister'],
  'home': ['rent', 'home', 'house', 'kings'],
  'bank': ['loan', 'bank'],
  'flight': ['travel', 'umrah', 'hajj', 'trip', 'ticket', 'flight', 'aitikaf'],
  'movie': ['entertain', 'movie', 'fun', 'netflix'],
  'invest': ['invest', 'psx', 'stock', 'profit', 'dividend'],
  'cash': ['salary', 'income', 'bonus', 'freelance', 'business', 'commission', 'pension', 'allowance', 'pocket'],
  'person': ['personal'],
};

String autoIconKey(String name, {bool income = false}) {
  final n = name.toLowerCase();
  for (final e in _keywordIcons.entries) {
    if (e.value.any(n.contains)) return e.key;
  }
  return income ? 'income' : 'other';
}

/// Resolves a stored icon string: `ic:key`, `img:/path`, or null (auto).
IconData iconFor(String? stored, String name, {bool income = false}) {
  if (stored != null && stored.startsWith('ic:')) {
    return iconCatalog[stored.substring(3)] ?? Icons.category_rounded;
  }
  return iconCatalog[autoIconKey(name, income: income)] ?? Icons.category_rounded;
}

Color _darken(Color c, [double amount = 0.35]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).withSaturation((hsl.saturation + 0.1).clamp(0.0, 1.0)).toColor();
}

Color colorFor(int? stored, int seed) =>
    stored != null ? Color(stored) : pickerColors[seed.abs() % pickerColors.length];

/// Rounded-square avatar with an icon or custom image.
class VisualAvatar extends StatelessWidget {
  const VisualAvatar({
    super.key,
    required this.name,
    this.stored,
    this.colorValue,
    this.seed = 0,
    this.size = 46,
    this.income = false,
    this.fallbackIcon,
  });

  final String name;
  final String? stored;
  final int? colorValue;
  final int seed;
  final double size;
  final bool income;
  final IconData? fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final color = colorFor(colorValue, seed);
    final radius = BorderRadius.circular(size * 0.32);
    if (stored != null && stored!.startsWith('img:')) {
      final file = File(stored!.substring(4));
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: radius,
          child: Image.file(file, width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round()),
        );
      }
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: dark ? 0.35 : 0.55), color.withValues(alpha: dark ? 0.2 : 0.3)],
        ),
      ),
      child: Icon(
        fallbackIcon ?? iconFor(stored, name, income: income),
        size: size * 0.5,
        color: dark ? color : _darken(color),
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 46});
  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = category;
    return VisualAvatar(
      name: c?.name ?? '',
      stored: c?.icon,
      colorValue: c?.colorValue,
      seed: c?.id ?? 0,
      size: size,
      income: c?.kind == 0,
    );
  }
}

const accountTypeIcons = <String, IconData>{
  'cash': Icons.payments_rounded,
  'bank': Icons.account_balance_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'savings': Icons.savings_rounded,
  'card': Icons.credit_card_rounded,
  'other': Icons.category_rounded,
};

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.account, this.size = 44});
  final Account account;
  final double size;

  @override
  Widget build(BuildContext context) {
    return VisualAvatar(
      name: account.name,
      stored: account.icon,
      colorValue: account.colorValue,
      seed: account.id,
      size: size,
      fallbackIcon: account.icon != null && account.icon!.startsWith('ic:')
          ? null
          : accountTypeIcons[inferAccountType(account.name, account.type)] ?? Icons.payments_rounded,
    );
  }
}
